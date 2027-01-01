package com.planplaytogether.expense.service;

import com.planplaytogether.common.error.ConstraintViolations;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.pagination.InstantIdCursor;
import com.planplaytogether.common.validation.TextInput;
import com.planplaytogether.expense.SettlementChangedEvent;
import com.planplaytogether.expense.domain.Settlement;
import com.planplaytogether.expense.domain.SettlementAction;
import com.planplaytogether.expense.domain.SettlementCreationPolicy;
import com.planplaytogether.expense.domain.SettlementStateMachine;
import com.planplaytogether.expense.domain.SettlementStatus;
import com.planplaytogether.expense.repository.SettlementPairLock;
import com.planplaytogether.expense.repository.SettlementRepository;
import com.planplaytogether.expense.repository.SettlementRow;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Settlements (contract §8): the debtor records a payment with a proof screenshot, the creditor confirms or rejects
 * it, the debtor may cancel it while it is pending. Only CONFIRMED settlements reduce a pair's balance. Rules come
 * from {@link SettlementCreationPolicy} and {@link SettlementStateMachine}; the schema's unique index allows one
 * PENDING settlement per pair ({@code 409 SETTLEMENT_ALREADY_PENDING}).
 * <p>Writes start with {@link PlanAccessGuard#lockForContentChange} (plan {@code FOR SHARE}): membership cannot
 * change meanwhile, and leave/remove see the result (they also refuse while a settlement of the member is pending,
 * see {@link ExpensePlanBalances}). Lock order: plan → pair advisory lock (create) → settlement row (decide).
 * <p>Create checks "nothing pending" <i>before</i> reading the balance: once no pending settlement is seen, an
 * earlier confirmation has committed and the (later) balance read includes it, so the same debt is never paid twice.
 * An expense edit racing a create is not serialised: the contract accepts that the debt may shrink after creation
 * (the pair then flips on confirmation).
 */
@Service
public class SettlementService {

    static final int NOTE_MAX = 500;
    static final int DEFAULT_LIMIT = 30;
    static final int MAX_LIMIT = 100;
    private static final String ONE_PENDING_PER_PAIR = "settlements_one_pending_per_pair_idx";
    private static final SettlementCreationPolicy POLICY = new SettlementCreationPolicy();
    private static final SettlementStateMachine STATES = new SettlementStateMachine();

    private final SettlementRepository settlements;
    private final SettlementPairLock pairLock;
    private final PlanAccessGuard access;
    private final PlanMembershipQuery memberships;
    private final PlanBalanceReader balances;
    private final MediaLibrary media;
    private final SettlementViewAssembler views;
    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public SettlementService(SettlementRepository settlements, SettlementPairLock pairLock, PlanAccessGuard access, PlanMembershipQuery memberships,
            PlanBalanceReader balances, MediaLibrary media, SettlementViewAssembler views,
            ApplicationEventPublisher publisher, Clock clock) {
        this.settlements = settlements;
        this.pairLock = pairLock;
        this.access = access;
        this.memberships = memberships;
        this.balances = balances;
        this.media = media;
        this.views = views;
        this.publisher = publisher;
        this.clock = clock;
    }

    /** The caller is the debtor and pays {@code toUserId} at most what they currently owe them. */
    @Transactional
    public SettlementView create(UUID planId, UUID userId, SettlementInput input) {
        PlanAccess plan = access.lockForContentChange(planId, userId);
        if (input.toUserId().equals(userId)) {
            throw DomainException.invalidField("toUserId", "must be someone else");
        }
        if (!memberships.activeMemberIds(planId).contains(input.toUserId())) {
            throw new DomainException(ErrorCode.PARTICIPANT_NOT_MEMBER,
                    "You can only settle up with current members of the plan.",
                    Map.of("userIds", List.of(input.toUserId())));
        }
        if (memberships.isGuest(planId, input.toUserId())) {
            throw new DomainException(ErrorCode.GUEST_CANNOT_SETTLE,
                    "This person is a guest without an account: they can settle up once they join the plan.",
                    Map.of("userIds", List.of(input.toUserId())));
        }
        if (input.currency() == null || !CurrencyMinorUnits.supportedCodes().contains(input.currency())) {
            throw DomainException.invalidField("amount.currency", "is not a supported currency");
        }
        String note = TextInput.optional(input.note(), "note", NOTE_MAX, true);
        Money amount = Money.of(input.amountMinor(), input.currency());
        pairLock.lock(planId, userId, input.toUserId());
        settlements.findPendingBetween(planId, userId, input.toUserId()).ifPresent(pending -> {
            throw alreadyPending(pending);
        });
        POLICY.validate(userId, userId, input.toUserId(), amount, plan.currency(), balances.balancesOf(planId));
        media.attach(input.proofMediaId(), userId, MediaKind.PROOF, planId, "proofMediaId");

        Settlement settlement;
        try {
            settlement = settlements.saveAndFlush(new Settlement(planId, userId, input.toUserId(),
                    amount.amountMinor(), amount.currency(), input.proofMediaId(), note, clock.instant()));
        } catch (DataIntegrityViolationException ex) {
            if (ConstraintViolations.isViolationOf(ex, ONE_PENDING_PER_PAIR)) {
                throw alreadyPending(null);   // backstop only: the pair lock serialises creates
            }
            throw ex;
        }
        publish(settlement, userId);
        return views.one(planId, settlement.getId());
    }

    /** Any member; newest first; {@code status} null = all. */
    @Transactional(readOnly = true)
    public CursorPage<SettlementView> list(UUID planId, UUID userId, SettlementStatus status, String cursor,
            Integer limit) {
        access.requireActiveMember(planId, userId);
        int size = limit == null ? DEFAULT_LIMIT : limit;
        if (size < 1 || size > MAX_LIMIT) {
            throw DomainException.invalidField("limit", "must be between 1 and " + MAX_LIMIT);
        }
        Limit fetch = Limit.of(size + 1);
        List<SettlementRow> rows;
        if (cursor == null || cursor.isBlank()) {
            rows = settlements.findFirstPage(planId, status, fetch);
        } else {
            InstantIdCursor after = InstantIdCursor.decode(cursor);
            rows = settlements.findPageAfter(planId, status, after.at(), after.id(), fetch);
        }
        String next = null;
        if (rows.size() > size) {
            rows = rows.subList(0, size);
            SettlementRow last = rows.getLast();
            next = new InstantIdCursor(last.createdAt(), last.id()).encode();
        }
        return new CursorPage<>(views.views(planId, rows), next);
    }

    @Transactional
    public SettlementView confirm(UUID settlementId, UUID userId) {
        return decide(settlementId, userId, SettlementAction.CONFIRM, null);
    }

    @Transactional
    public SettlementView reject(UUID settlementId, UUID userId, String reason) {
        return decide(settlementId, userId, SettlementAction.REJECT, reason);
    }

    @Transactional
    public SettlementView cancel(UUID settlementId, UUID userId) {
        return decide(settlementId, userId, SettlementAction.CANCEL, null);
    }

    /** Wrong party → {@code 403 FORBIDDEN} (before the state is revealed); terminal → {@code 409}. */
    private SettlementView decide(UUID settlementId, UUID userId, SettlementAction action, String reason) {
        // plan_id never changes, so reading it before the plan lock is safe.
        UUID planId = settlements.findPlanId(settlementId).orElseThrow(SettlementService::notFound);
        access.lockForContentChange(planId, userId);
        if (action == SettlementAction.REJECT) {
            reason = TextInput.optional(reason, "reason", NOTE_MAX, true);
            if (reason == null) {
                throw DomainException.invalidField("reason", "must not be blank");
            }
        }
        Settlement settlement = settlements.findForUpdate(settlementId).orElseThrow(SettlementService::notFound);
        SettlementStatus next = STATES.transition(settlement.getStatus(), action, userId, settlement.getFromUser(),
                settlement.getToUser());
        settlement.decide(next, reason, clock.instant());
        settlements.flush();   // bumps version now, so the answer carries it
        publish(settlement, userId);
        return views.one(planId, settlementId);
    }

    private void publish(Settlement settlement, UUID actorId) {
        publisher.publishEvent(new SettlementChangedEvent(settlement.getPlanId(), settlement.getId(), actorId,
                settlement.getFromUser(), settlement.getToUser(),
                Money.of(settlement.getAmountMinor(), settlement.getCurrency()), settlement.getStatus().name()));
    }

    private static DomainException alreadyPending(UUID pendingId) {
        return new DomainException(ErrorCode.SETTLEMENT_ALREADY_PENDING,
                "A settlement between you two is still waiting for confirmation.",
                pendingId == null ? Map.of() : Map.of("settlementId", pendingId));
    }

    static DomainException notFound() {
        return new DomainException(ErrorCode.SETTLEMENT_NOT_FOUND, "This settlement does not exist.");
    }
}
