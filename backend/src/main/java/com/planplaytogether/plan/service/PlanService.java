package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.ConstraintViolations;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.pagination.InstantIdCursor;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.PlanScheduleGuard;
import com.planplaytogether.plan.domain.Plan;
import com.planplaytogether.plan.domain.PlanMember;
import com.planplaytogether.plan.repository.PlanCardRow;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Plans: create, "my plans" (keyset pages), detail, edit. Editing is OWNER-only and optimistic ({@code version}).
 * A currency change is refused by the schema once any expense or settlement (also soft-deleted) uses the plan
 * currency; that FK violation becomes {@code 409 PLAN_CURRENCY_LOCKED}.
 * <p>The cover ({@code coverMediaId}) is a {@code PLAN_COVER} upload of the caller, attached through
 * {@link MediaLibrary}; a replaced or removed cover is released after the flush, which queues its file for deletion.
 */
@Service
public class PlanService {

    static final int DEFAULT_PAGE_SIZE = 30;
    private static final String COVER_FIELD = "coverMediaId";
    private static final String[] CURRENCY_LOCK_CONSTRAINTS = {"expenses_plan_currency_fk", "settlements_plan_currency_fk"};

    private final PlanRepository plans;
    private final PlanMemberRepository members;
    private final PlanAccessGuard access;
    private final PlanViewAssembler views;
    private final ObjectProvider<PlanScheduleGuard> scheduleGuard;
    private final MediaLibrary media;
    private final Clock clock;

    public PlanService(PlanRepository plans, PlanMemberRepository members, PlanAccessGuard access,
            PlanViewAssembler views, ObjectProvider<PlanScheduleGuard> scheduleGuard, MediaLibrary media,
            Clock clock) {
        this.plans = plans;
        this.members = members;
        this.access = access;
        this.views = views;
        this.scheduleGuard = scheduleGuard;
        this.media = media;
        this.clock = clock;
    }

    /** Creates the plan with the creator as its ACTIVE OWNER, in one transaction. */
    @Transactional
    public PlanDetailView create(UUID userId, NewPlan request) {
        String title = PlanFieldRules.title(request.title());
        String description = PlanFieldRules.description(request.description());
        String destination = PlanFieldRules.destination(request.destination());
        PlanFieldRules.dates(request.startDate(), request.endDate());
        String currency = PlanFieldRules.currency(request.currency());

        Instant now = clock.instant();
        Plan plan = plans.save(new Plan(title, description, destination, request.startDate(), request.endDate(),
                currency, userId, now));
        members.save(PlanMember.join(plan.getId(), userId, PlanRole.OWNER, now));
        members.flush();
        if (request.coverMediaId() != null) {
            // The plan row exists now (media_objects.plan_id references it); nobody else can see it yet.
            media.attach(request.coverMediaId(), userId, MediaKind.PLAN_COVER, plan.getId(), COVER_FIELD);
            if (plans.setInitialCover(plan.getId(), request.coverMediaId()) != 1) {   // cannot happen: invariant check
                throw new IllegalStateException("setInitialCover is only for a plan created in this transaction");
            }
        }
        return views.detail(userId, plan.getId(), PlanRole.OWNER);
    }

    /** My ACTIVE plans, most recently joined first. */
    @Transactional(readOnly = true)
    public CursorPage<PlanSummaryView> myPlans(UUID userId, String cursor, int limit) {
        Limit fetch = Limit.of(limit + 1);   // one extra row tells whether another page exists
        List<PlanCardRow> rows = cursor == null || cursor.isBlank()
                ? plans.findMyPlansFirstPage(userId, fetch)
                : afterCursor(userId, InstantIdCursor.decode(cursor), fetch);
        boolean more = rows.size() > limit;
        List<PlanCardRow> page = more ? rows.subList(0, limit) : rows;
        String next = more ? new InstantIdCursor(page.getLast().joinedAt(), page.getLast().id()).encode() : null;
        return new CursorPage<>(views.summaries(userId, page), next);
    }

    @Transactional(readOnly = true)
    public PlanDetailView detail(UUID planId, UUID userId) {
        PlanAccess member = access.requireActiveMember(planId, userId);
        return views.detail(userId, planId, member.role());
    }

    @Transactional
    public PlanDetailView update(UUID planId, UUID userId, PlanChanges changes) {
        access.requireOwner(planId, userId);
        // Lock, then re-check: an ownership transfer does not bump the plan's version, and under the lock the
        // version check below cannot be overtaken by a concurrent PATCH (so 409 always carries currentVersion).
        Plan plan = plans.findByIdForUpdate(planId)
                .orElseThrow(() -> new DomainException(ErrorCode.PLAN_NOT_FOUND, "This plan does not exist."));
        access.requireOwner(planId, userId);
        if (plan.getVersion() != changes.version()) {
            throw new DomainException(ErrorCode.VERSION_CONFLICT,
                    "Someone else changed this plan in the meantime. Reload and try again.",
                    Map.of("currentVersion", plan.getVersion()));
        }
        Instant now = clock.instant();
        // The cover first: attach flushes the persistence context, so a field changed before it would be written
        // (and the version bumped) twice. The plan row is locked FOR UPDATE, which covers attach's lock requirement.
        UUID cover = changes.coverMediaId() == null ? plan.getCoverMediaId() : changes.coverMediaId().orElse(null);
        boolean coverChanged = !Objects.equals(cover, plan.getCoverMediaId());
        if (coverChanged && cover != null) {
            media.attach(cover, userId, MediaKind.PLAN_COVER, planId, COVER_FIELD);
        }
        UUID replacedCover = coverChanged ? plan.getCoverMediaId() : null;
        if (coverChanged) {
            plan.changeCover(cover, now);
        }

        if (changes.title() != null) {
            String title = PlanFieldRules.title(required(changes.title(), "title"));
            if (!title.equals(plan.getTitle())) {
                plan.changeTitle(title, now);
            }
        }
        if (changes.description() != null) {
            String description = PlanFieldRules.description(changes.description().orElse(null));
            if (!Objects.equals(description, plan.getDescription())) {
                plan.changeDescription(description, now);
            }
        }
        if (changes.destination() != null) {
            String destination = PlanFieldRules.destination(changes.destination().orElse(null));
            if (!Objects.equals(destination, plan.getDestination())) {
                plan.changeDestination(destination, now);
            }
        }
        if (changes.startDate() != null || changes.endDate() != null) {
            LocalDate start = changes.startDate() == null ? plan.getStartDate() : required(changes.startDate(), "startDate");
            LocalDate end = changes.endDate() == null ? plan.getEndDate() : required(changes.endDate(), "endDate");
            PlanFieldRules.dates(start, end);
            if (!start.equals(plan.getStartDate()) || !end.equals(plan.getEndDate())) {
                rejectOrphanedEvents(planId, start, end);
                plan.reschedule(start, end, now);
            }
        }
        if (changes.currency() != null) {
            String currency = PlanFieldRules.currency(required(changes.currency(), "currency"));
            if (!currency.equals(plan.getCurrency())) {
                plan.changeCurrency(currency, now);
            }
        }

        try {
            plans.flush();
        } catch (DataIntegrityViolationException ex) {
            if (ConstraintViolations.isViolationOf(ex, CURRENCY_LOCK_CONSTRAINTS)) {
                throw new DomainException(ErrorCode.PLAN_CURRENCY_LOCKED,
                        "The currency can't change once expenses or settlements exist in this plan.");
            }
            throw ex;
        }
        if (replacedCover != null) {
            media.release(List.of(replacedCover));   // after the flush: nothing references it any more
        }
        return views.detail(userId, planId, PlanRole.OWNER);
    }

    private List<PlanCardRow> afterCursor(UUID userId, InstantIdCursor cursor, Limit fetch) {
        return plans.findMyPlansAfter(userId, cursor.at(), cursor.id(), fetch);
    }

    private void rejectOrphanedEvents(UUID planId, LocalDate start, LocalDate end) {
        PlanScheduleGuard guard = scheduleGuard.getIfAvailable();
        List<UUID> outside = guard == null ? List.of() : guard.eventIdsOutside(planId, start, end);
        if (!outside.isEmpty()) {
            throw new DomainException(ErrorCode.EVENT_OUTSIDE_PLAN_DATES,
                    "Some events would fall outside the new dates. Move them first.",
                    Map.of("eventIds", outside));
        }
    }

    private static <T> T required(Optional<T> value, String field) {
        return value.orElseThrow(() -> DomainException.invalidField(field, "cannot be cleared"));
    }
}
