package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.plan.OpenBalance;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.MembershipEndedEvent;
import com.planplaytogether.plan.PlanBalances;
import com.planplaytogether.plan.PlanDeletedEvent;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import com.planplaytogether.plan.domain.Plan;
import com.planplaytogether.plan.domain.PlanMember;
import com.planplaytogether.plan.domain.PlanMemberKey;
import com.planplaytogether.plan.repository.MemberRow;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.time.Clock;
import java.time.Instant;
import java.util.EnumSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Member list, leave, remove and ownership transfer (contract §6). Every change first row-locks the plan, so two
 * changes on one plan (e.g. the last two members leaving at once) run one after the other and see each other's
 * result; owner-only actions re-check the role after taking the lock. Leaving/removal needs a zero balance with everyone ({@link PlanBalances}); the OWNER must transfer
 * ownership before leaving while others remain; the last ACTIVE member leaving soft-deletes the plan (restorable).
 * Guests don't count as "others" there (they can't own a plan), and are removed through {@link GuestService}.
 */
@Service
public class MembershipService {

    private final PlanRepository plans;
    private final PlanMemberRepository members;
    private final PlanAccessGuard access;
    private final UserAccounts users;
    private final ObjectProvider<PlanBalances> balances;
    private final PlanProperties properties;
    private final Clock clock;
    private final ApplicationEventPublisher events;

    public MembershipService(PlanRepository plans, PlanMemberRepository members, PlanAccessGuard access,
            UserAccounts users, ObjectProvider<PlanBalances> balances, PlanProperties properties, Clock clock, ApplicationEventPublisher events) {
        this.events = events;
        this.plans = plans;
        this.members = members;
        this.access = access;
        this.users = users;
        this.balances = balances;
        this.properties = properties;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public List<PlanMemberView> list(UUID planId, UUID userId, boolean includeFormer) {
        access.requireActiveMember(planId, userId);
        EnumSet<MemberStatus> statuses = includeFormer ? EnumSet.allOf(MemberStatus.class) : EnumSet.of(MemberStatus.ACTIVE);
        List<MemberRow> rows = members.findMembers(planId, statuses);
        Map<UUID, UserSummary> summaries = users.summariesOf(rows.stream().map(MemberRow::userId).toList());
        return rows.stream()
                // A removed guest was in no expense: nothing to show them for.
                .filter(row -> summaries.containsKey(row.userId())
                        && (row.addedBy() == null || row.status() == MemberStatus.ACTIVE))
                .map(row -> new PlanMemberView(
                        summaries.get(row.userId()).asFormerMember(row.status() != MemberStatus.ACTIVE),
                        row.role(), row.status(), row.joinedAt(), row.leftAt(), row.addedBy()))
                .toList();
    }

    @Transactional
    public void leave(UUID planId, UUID userId) {
        access.requireActiveMember(planId, userId);
        Plan plan = lockPlan(planId);
        PlanMember me = activeMember(planId, userId, ErrorCode.NOT_PLAN_MEMBER);
        // Guests can't own or keep the plan: with only guests left, leaving is like being the last member.
        long othersActive = members.countActiveWithAccount(planId) - 1;
        if (me.getRole() == PlanRole.OWNER && othersActive > 0) {
            throw new DomainException(ErrorCode.OWNER_MUST_TRANSFER,
                    "Transfer ownership to another member before leaving.");
        }
        rejectOpenBalances(planId, userId, plan.getCurrency());

        Instant now = clock.instant();
        me.leave(now);
        events.publishEvent(new MembershipEndedEvent(planId, userId, userId, false, now));
        if (othersActive == 0) {
            plan.softDelete(userId, now, properties.restoreWindow());
            events.publishEvent(new PlanDeletedEvent(planId, userId));
        }
    }

    @Transactional
    public void remove(UUID planId, UUID ownerId, UUID memberId) {
        access.requireOwner(planId, ownerId);
        if (memberId.equals(ownerId)) {
            throw new DomainException(ErrorCode.FORBIDDEN, "You can't remove yourself. Transfer ownership and leave.");
        }
        Plan plan = lockPlan(planId);
        access.requireOwner(planId, ownerId);   // still the owner now that concurrent transfers are excluded?
        PlanMember member = activeMember(planId, memberId, ErrorCode.USER_NOT_FOUND);
        if (member.isGuest()) {
            throw DomainException.invalidField("userId", "is a guest: remove them with DELETE /plans/{planId}/guests/{guestId}");
        }
        rejectOpenBalances(planId, memberId, plan.getCurrency());
        Instant now = clock.instant();
        member.remove(now);
        events.publishEvent(new MembershipEndedEvent(planId, memberId, ownerId, true, now));
    }

    /** The old owner becomes MEMBER first: only one ACTIVE OWNER may exist at any moment (unique index). */
    @Transactional
    public void transferOwnership(UUID planId, UUID ownerId, UUID newOwnerId) {
        PlanAccess owner = access.requireOwner(planId, ownerId);
        if (newOwnerId.equals(owner.userId())) {
            throw DomainException.invalidField("newOwnerId", "must be another member");
        }
        lockPlan(planId);
        access.requireOwner(planId, ownerId);   // still the owner now that concurrent transfers are excluded?
        PlanMember current = activeMember(planId, ownerId, ErrorCode.FORBIDDEN);
        PlanMember next = members.findById(new PlanMemberKey(planId, newOwnerId))
                .filter(PlanMember::isActive)
                .orElseThrow(() -> DomainException.invalidField("newOwnerId", "must be an active member of this plan"));
        if (next.isGuest()) {
            throw DomainException.invalidField("newOwnerId", "must be a member with an account, not a guest");
        }
        current.makeMember();
        members.flush();
        next.makeOwner();
    }

    private Plan lockPlan(UUID planId) {
        return plans.findByIdForUpdate(planId)
                .filter(plan -> !plan.isDeleted())
                .orElseThrow(() -> new DomainException(ErrorCode.PLAN_NOT_FOUND, "This plan does not exist."));
    }

    private PlanMember activeMember(UUID planId, UUID userId, ErrorCode otherwise) {
        return members.findById(new PlanMemberKey(planId, userId))
                .filter(PlanMember::isActive)
                .orElseThrow(() -> new DomainException(otherwise, otherwise == ErrorCode.USER_NOT_FOUND
                        ? "This person is not an active member of the plan."
                        : "You are not allowed to do this."));
    }

    private void rejectOpenBalances(UUID planId, UUID userId, String currency) {
        PlanBalances source = balances.getIfAvailable();
        List<OpenBalance> open = source == null ? List.of() : source.openBalances(planId, userId);
        if (open.isEmpty()) {
            return;
        }
        Map<UUID, UserSummary> summaries = users.summariesOf(open.stream().map(OpenBalance::otherUserId).toList());
        List<OpenBalanceDetail> details = open.stream()
                .map(balance -> new OpenBalanceDetail(summaries.get(balance.otherUserId()),
                        Money.of(balance.netMinor(), currency), balance.pendingSettlementId()))
                .toList();
        throw new DomainException(ErrorCode.MEMBER_HAS_OPEN_BALANCE,
                "All balances in this plan must be settled first, and no payment may be waiting for confirmation.", Map.of("balances", details));
    }
}
