package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanBalances;
import com.planplaytogether.plan.PlanDeletedEvent;
import com.planplaytogether.plan.PlanContentCounter;
import com.planplaytogether.plan.PlanContentKind;
import com.planplaytogether.plan.PlanDebt;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import com.planplaytogether.plan.domain.Plan;
import com.planplaytogether.plan.domain.PlanMember;
import com.planplaytogether.plan.domain.PlanMemberKey;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanPurgeRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.EnumMap;
import java.util.EnumSet;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.data.domain.Limit;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Plan deletion (contract §6): preview, soft delete with typed-title confirmation, the "recently deleted" list and
 * restore. Delete and restore row-lock the plan, so they serialize with membership changes and with
 * {@code PlanPurgeJob} (which skips locked plans). The hard delete itself is {@link PlanPurgeService}.
 */
@Service
public class PlanDeletionService {

    private static final Logger log = LoggerFactory.getLogger(PlanDeletionService.class);

    /** {@code GET /plans/deleted} is not paged: the 30-day window keeps it short, this caps it. */
    static final int MAX_DELETED_LISTED = 100;

    private final PlanRepository plans;
    private final PlanMemberRepository members;
    private final PlanPurgeRepository purges;
    private final PlanAccessGuard access;
    private final PlanViewAssembler views;
    private final UserAccounts users;
    private final ObjectProvider<PlanContentCounter> counters;
    private final ObjectProvider<PlanBalances> balances;
    private final PlanProperties properties;
    private final Clock clock;
    private final ApplicationEventPublisher events;

    public PlanDeletionService(PlanRepository plans, PlanMemberRepository members, PlanPurgeRepository purges,
            PlanAccessGuard access, PlanViewAssembler views, UserAccounts users,
            ObjectProvider<PlanContentCounter> counters, ObjectProvider<PlanBalances> balances,
            PlanProperties properties, Clock clock, ApplicationEventPublisher events) {
        this.events = events;
        this.plans = plans;
        this.members = members;
        this.purges = purges;
        this.access = access;
        this.views = views;
        this.users = users;
        this.counters = counters;
        this.balances = balances;
        this.properties = properties;
        this.clock = clock;
    }

    /** Counts come from the modules that own the content; open balances are shown, they do not block deletion. */
    @Transactional(readOnly = true)
    public DeletionPreviewView preview(UUID planId, UUID userId) {
        PlanAccess owner = access.requireOwner(planId, userId);
        Map<PlanContentKind, Long> counts = new EnumMap<>(PlanContentKind.class);
        counters.orderedStream().forEach(counter ->
                counter.countByKind(planId).forEach((kind, count) -> counts.merge(kind, count, Long::sum)));

        PlanBalances source = balances.getIfAvailable();
        List<PlanDebt> debts = source == null ? List.of() : source.openDebts(planId);
        Set<UUID> people = new HashSet<>();
        debts.forEach(debt -> {
            people.add(debt.fromUserId());
            people.add(debt.toUserId());
        });
        Map<UUID, UserSummary> summaries = users.summariesOf(people);
        Set<UUID> active = members.findUserIds(planId, EnumSet.of(MemberStatus.ACTIVE));
        List<PlanDebtView> openBalances = debts.stream()
                .filter(debt -> knownPeople(summaries, debt))
                .map(debt -> new PlanDebtView(person(summaries, active, debt.fromUserId()),
                        person(summaries, active, debt.toUserId()), Money.of(debt.amountMinor(), owner.currency())))
                .toList();

        return new DeletionPreviewView(counts.getOrDefault(PlanContentKind.EVENTS, 0L),
                counts.getOrDefault(PlanContentKind.PHOTOS, 0L), counts.getOrDefault(PlanContentKind.EXPENSES, 0L),
                counts.getOrDefault(PlanContentKind.MESSAGES, 0L), openBalances);
    }

    /**
     * OWNER only; {@code confirmTitle} must equal the title exactly (surrounding spaces ignored), else
     * {@code 422 CONFIRMATION_MISMATCH}. Memberships stay as they are, so a restore brings everyone back.
     */
    @Transactional
    public PlanDeletionView delete(UUID planId, UUID userId, String confirmTitle) {
        access.requireOwner(planId, userId);
        Plan plan = lockPlan(planId);
        access.requireOwner(planId, userId);   // still the owner now that concurrent transfers are excluded?
        if (!confirmTitle.strip().equals(plan.getTitle())) {
            throw new DomainException(ErrorCode.CONFIRMATION_MISMATCH,
                    "Type the plan's title exactly as shown to delete it.");
        }
        plan.softDelete(userId, now(), properties.restoreWindow());
        events.publishEvent(new PlanDeletedEvent(planId, userId));
        return new PlanDeletionView(plan.getDeletedAt(), plan.getPurgeAfter());
    }

    @Transactional(readOnly = true)
    public List<DeletedPlanView> deletedBy(UUID userId) {
        return plans.findRestorableDeletedBy(userId, now(), Limit.of(MAX_DELETED_LISTED)).stream()
                .map(row -> new DeletedPlanView(row.id(), row.title(), row.deletedAt(), row.purgeAfter()))
                .toList();
    }

    /**
     * Only the user who deleted the plan ({@code deleted_by}), whatever their membership status now; they come back as
     * the ACTIVE OWNER and any other ACTIVE OWNER becomes MEMBER (one active owner per plan, unique index). For anyone
     * else a deleted plan does not exist ({@code 404}). Past {@code purge_after}, or once purged (tombstone):
     * {@code 410 PLAN_PURGED}. Restoring a plan that is not deleted is answered like a detail read, so a retried
     * restore succeeds.
     */
    @Transactional
    public PlanDetailView restore(UUID planId, UUID userId) {
        Instant now = now();
        Optional<Plan> found = plans.findByIdForUpdate(planId);
        if (found.isEmpty()) {
            throw purges.isPurgedFor(planId, userId) ? purged() : notFound();
        }
        Plan plan = found.get();
        if (!plan.isDeleted()) {
            PlanAccess member = access.requireActiveMember(planId, userId);
            return views.detail(userId, planId, member.role());
        }
        if (!userId.equals(plan.getDeletedBy())) {
            throw notFound();
        }
        if (!now.isBefore(plan.getPurgeAfter())) {
            throw purged();
        }

        plan.restore(now);
        members.findActiveOwner(planId)
                .filter(owner -> !owner.getUserId().equals(userId))
                .ifPresent(owner -> {
                    owner.makeMember();
                    members.flush();
                });
        Optional<PlanMember> me = members.findById(new PlanMemberKey(planId, userId));
        if (me.isEmpty()) {
            members.save(PlanMember.join(planId, userId, PlanRole.OWNER, now));
        } else {
            if (!me.get().isActive()) {
                me.get().rejoin(now);
            }
            me.get().makeOwner();
        }
        plans.flush();
        return views.detail(userId, planId, PlanRole.OWNER);
    }

    private Plan lockPlan(UUID planId) {
        return plans.findByIdForUpdate(planId).filter(plan -> !plan.isDeleted()).orElseThrow(PlanDeletionService::notFound);
    }

    /** Microseconds, like timestamptz: the times answered now equal the ones read back later. */
    private Instant now() {
        return clock.instant().truncatedTo(ChronoUnit.MICROS);
    }

    /** FKs make a missing user impossible; if it ever happens, say so instead of silently hiding a balance. */
    private static boolean knownPeople(Map<UUID, UserSummary> summaries, PlanDebt debt) {
        boolean known = summaries.containsKey(debt.fromUserId()) && summaries.containsKey(debt.toUserId());
        if (!known) {
            log.warn("Open balance {} -> {} left out of the deletion preview: user not found", debt.fromUserId(),
                    debt.toUserId());
        }
        return known;
    }

    private static UserSummary person(Map<UUID, UserSummary> summaries, Set<UUID> active, UUID userId) {
        return summaries.get(userId).asFormerMember(!active.contains(userId));
    }

    private static DomainException notFound() {
        return new DomainException(ErrorCode.PLAN_NOT_FOUND, "This plan does not exist.");
    }

    private static DomainException purged() {
        return new DomainException(ErrorCode.PLAN_PURGED, "This plan was permanently deleted and can't be restored.");
    }
}
