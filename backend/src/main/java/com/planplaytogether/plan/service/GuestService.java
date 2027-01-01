package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.plan.GuestAddedEvent;
import com.planplaytogether.plan.GuestAttendance;
import com.planplaytogether.plan.GuestExpenseUsage;
import com.planplaytogether.plan.GuestRenamedEvent;
import com.planplaytogether.plan.MembershipEndedEvent;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.PlanMember;
import com.planplaytogether.plan.domain.PlanMemberKey;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Guests (contract §6 "Guests"): a person added by name, without an account, who takes part in expenses and events
 * like any ACTIVE member. Any member adds one; only whoever added the guest, or the owner, renames or removes it.
 * Every change row-locks the plan first ({@code FOR UPDATE}), then re-checks the caller as it is after the lock.
 */
@Service
public class GuestService {

    /** At most this many ACTIVE guests per plan. */
    static final int MAX_GUESTS = 50;

    private final PlanRepository plans;
    private final PlanMemberRepository members;
    private final PlanAccessGuard access;
    private final UserAccounts users;
    private final ObjectProvider<GuestExpenseUsage> expenseUsage;
    private final ObjectProvider<GuestAttendance> attendance;
    private final Clock clock;
    private final ApplicationEventPublisher events;

    public GuestService(PlanRepository plans, PlanMemberRepository members, PlanAccessGuard access,
            UserAccounts users, ObjectProvider<GuestExpenseUsage> expenseUsage,
            ObjectProvider<GuestAttendance> attendance, Clock clock, ApplicationEventPublisher events) {
        this.plans = plans;
        this.members = members;
        this.access = access;
        this.users = users;
        this.expenseUsage = expenseUsage;
        this.attendance = attendance;
        this.clock = clock;
        this.events = events;
    }

    @Transactional
    public PlanMemberView add(UUID planId, UUID actorId, String displayName) {
        access.requireActiveMember(planId, actorId);
        lockPlan(planId);
        access.requireActiveMember(planId, actorId);
        if (members.countActive(planId) - members.countActiveWithAccount(planId) >= MAX_GUESTS) {
            throw DomainException.invalidField("displayName", "a plan has at most " + MAX_GUESTS + " guests");
        }
        UUID guestId = users.createGuest(displayName);
        Instant now = clock.instant();
        PlanMember guest = members.save(PlanMember.addGuest(planId, guestId, actorId, now));
        events.publishEvent(new GuestAddedEvent(planId, guestId, actorId, now));
        return view(guest);
    }

    @Transactional
    public PlanMemberView rename(UUID planId, UUID actorId, UUID guestId, String displayName) {
        PlanMember guest = lockForChange(planId, actorId, guestId);
        users.renameGuest(guestId, displayName);
        events.publishEvent(new GuestRenamedEvent(planId, guestId, actorId));
        return view(guest);
    }

    /** Only a guest in no expense; they also stop "going" to events. {@code 409 GUEST_IN_USE} otherwise. */
    @Transactional
    public void remove(UUID planId, UUID actorId, UUID guestId) {
        PlanMember guest = lockForChange(planId, actorId, guestId);
        GuestExpenseUsage usage = expenseUsage.getIfAvailable();
        long expenses = usage == null ? 0 : usage.expensesInvolving(planId, guestId);
        if (expenses > 0) {
            throw new DomainException(ErrorCode.GUEST_IN_USE,
                    "This guest is in expenses. Remove them from those expenses first.",
                    Map.of("expenseCount", expenses));
        }
        GuestAttendance going = attendance.getIfAvailable();
        if (going != null) {
            going.dropAttendance(planId, guestId);
        }
        Instant now = clock.instant();
        guest.remove(now);
        events.publishEvent(new MembershipEndedEvent(planId, guestId, actorId, true, now));
    }

    private PlanMember lockForChange(UUID planId, UUID actorId, UUID guestId) {
        access.requireActiveMember(planId, actorId);
        lockPlan(planId);
        PlanAccess actor = access.requireActiveMember(planId, actorId);   // as it is now (e.g. after a transfer)
        PlanMember guest = members.findById(new PlanMemberKey(planId, guestId))
                .filter(member -> member.isActive() && member.isGuest())
                .orElseThrow(() -> new DomainException(ErrorCode.USER_NOT_FOUND, "This guest is not in the plan."));
        if (actor.role() != PlanRole.OWNER && !actorId.equals(guest.getAddedBy())) {
            throw new DomainException(ErrorCode.FORBIDDEN, "Only whoever added this guest, or the owner, can do this.");
        }
        return guest;
    }

    private void lockPlan(UUID planId) {
        plans.findByIdForUpdate(planId)
                .filter(plan -> !plan.isDeleted())
                .orElseThrow(() -> new DomainException(ErrorCode.PLAN_NOT_FOUND, "This plan does not exist."));
    }

    private PlanMemberView view(PlanMember guest) {
        UserSummary summary = users.summariesOf(List.of(guest.getUserId())).get(guest.getUserId());
        return new PlanMemberView(summary, guest.getRole(), guest.getStatus(), guest.getJoinedAt(), null,
                guest.getAddedBy());
    }
}
