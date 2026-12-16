package com.planplaytogether.expense.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.pagination.InstantIdCursor;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.ExpenseDeletedEvent;
import com.planplaytogether.expense.ExpenseEditedEvent;
import com.planplaytogether.expense.ExpenseLoggedEvent;
import com.planplaytogether.expense.domain.Expense;
import com.planplaytogether.expense.domain.ExpenseDetails;
import com.planplaytogether.expense.domain.ExpenseTerms;
import com.planplaytogether.expense.domain.SplitShare;
import com.planplaytogether.expense.repository.ExpenseRepository;
import com.planplaytogether.expense.repository.ExpenseRow;
import com.planplaytogether.expense.repository.ExpenseSplitRepository;
import com.planplaytogether.itinerary.ItineraryEvents;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import java.time.Clock;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Expenses (contract §8). Writes lock in the order plan ({@link PlanAccessGuard#lockForContentChange}, so nobody can
 * leave with a balance this write creates) → linked event ({@code FOR SHARE}) → expense ({@code FOR UPDATE}), the same
 * order event deletion uses. The FX snapshot and the split are computed once here and stored (CLAUDE.md rule 4).
 */
@Service
public class ExpenseService {

    static final int DEFAULT_LIMIT = 30;
    static final int MAX_LIMIT = 100;

    private final ExpenseRepository expenses;
    private final ExpenseSplitRepository splits;
    private final PlanAccessGuard access;
    private final PlanMembershipQuery memberships;
    private final ItineraryEvents events;
    private final ExpenseViewAssembler views;
    private final MediaLibrary media;
    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public ExpenseService(ExpenseRepository expenses, ExpenseSplitRepository splits, PlanAccessGuard access,
            PlanMembershipQuery memberships, ItineraryEvents events, ExpenseViewAssembler views, MediaLibrary media,
            ApplicationEventPublisher publisher, Clock clock) {
        this.expenses = expenses;
        this.splits = splits;
        this.access = access;
        this.memberships = memberships;
        this.events = events;
        this.views = views;
        this.media = media;
        this.publisher = publisher;
        this.clock = clock;
    }

    @Transactional
    public ExpenseDetailView create(UUID planId, UUID userId, ExpenseInput input) {
        PlanAccess plan = access.lockForContentChange(planId, userId);
        ExpenseDetails details = ExpenseRules.details(input);
        if (details.eventId() != null) {
            events.lockActiveEvent(planId, details.eventId());
        }
        ExpenseTerms terms = ExpenseRules.terms(input, plan.currency());
        requireActive(planId, terms.people());

        if (details.receiptMediaId() != null) {
            media.attach(details.receiptMediaId(), userId, MediaKind.RECEIPT, planId, "receiptMediaId");
        }
        Expense expense = expenses.saveAndFlush(new Expense(planId, terms, details, userId, clock.instant()));
        splits.replace(expense.getId(), planId, terms.paidBy(), terms.shares());
        publisher.publishEvent(new ExpenseLoggedEvent(planId, expense.getId(), userId, details.title(),
                terms.snapshot().converted()));
        return views.detail(planId, userId, expense.getId());
    }

    /** Newest first; {@code eventId} narrows the list to one event's expenses. */
    @Transactional(readOnly = true)
    public CursorPage<ExpenseSummaryView> list(UUID planId, UUID userId, UUID eventId, String cursor, Integer limit) {
        access.requireActiveMember(planId, userId);
        int size = limit == null ? DEFAULT_LIMIT : limit;
        if (size < 1 || size > MAX_LIMIT) {
            throw DomainException.invalidField("limit", "must be between 1 and " + MAX_LIMIT);
        }
        Limit fetch = Limit.of(size + 1);
        List<ExpenseRow> rows;
        if (cursor == null || cursor.isBlank()) {
            rows = expenses.findFirstPage(planId, eventId, fetch);
        } else {
            InstantIdCursor after = InstantIdCursor.decode(cursor);
            rows = expenses.findPageAfter(planId, eventId, after.at(), after.id(), fetch);
        }
        String next = null;
        if (rows.size() > size) {
            rows = rows.subList(0, size);
            ExpenseRow last = rows.getLast();
            next = new InstantIdCursor(last.createdAt(), last.id()).encode();
        }
        return new CursorPage<>(views.summaries(planId, userId, rows), next);
    }

    @Transactional(readOnly = true)
    public ExpenseDetailView detail(UUID expenseId, UUID userId) {
        UUID planId = expenses.findPlanId(expenseId).orElseThrow(ExpenseService::notFound);
        access.requireActiveMember(planId, userId);
        return views.detail(planId, userId, expenseId);
    }

    /**
     * Full replacement by the creator, the payer or the plan OWNER. Once a former member is involved only title and
     * event link may change ({@code 409 EXPENSE_HAS_FORMER_MEMBER}). Sending the current values keeps {@code version}.
     */
    @Transactional
    public ExpenseDetailView update(UUID expenseId, UUID userId, ExpenseInput input, long version) {
        UUID planId = expenses.findPlanId(expenseId).orElseThrow(ExpenseService::notFound);
        PlanAccess plan = access.lockForContentChange(planId, userId);
        ExpenseDetails details = ExpenseRules.details(input);
        if (details.eventId() != null) {
            events.lockActiveEvent(planId, details.eventId());
        }
        Expense expense = expenses.findActiveForUpdate(expenseId).orElseThrow(ExpenseService::notFound);
        requireMayChange(expense, plan);
        if (expense.getVersion() != version) {
            throw new DomainException(ErrorCode.VERSION_CONFLICT,
                    "Someone else changed this expense in the meantime. Reload and try again.",
                    Map.of("currentVersion", expense.getVersion()));
        }

        ExpenseTerms terms = ExpenseRules.terms(input, plan.currency());
        ExpenseTerms current = expense.terms(currentShares(expenseId));
        boolean termsChanged = !terms.equals(current);
        if (termsChanged) {
            requireNoFormerMember(planId, current.people());
            requireActive(planId, terms.people());
        }
        ExpenseDetails was = expense.details();
        boolean receiptChanged = !Objects.equals(details.receiptMediaId(), was.receiptMediaId());
        if (receiptChanged && details.receiptMediaId() != null) {
            // Before any entity change: attach flushes the persistence context, which would bump version twice.
            media.attach(details.receiptMediaId(), userId, MediaKind.RECEIPT, planId, "receiptMediaId");
        }
        UUID replacedReceipt = receiptChanged ? was.receiptMediaId() : null;
        if (termsChanged) {
            expense.changeTerms(terms, clock.instant());
        }
        boolean detailsChanged = !details.equals(was);
        if (detailsChanged) {
            expense.changeDetails(details, clock.instant());
        }
        // One flush, so one version bump however much changed; a payer change also cascades to the split rows' FK
        // before they are replaced.
        expenses.flush();
        if (termsChanged) {
            splits.replace(expenseId, planId, terms.paidBy(), terms.shares());
        }
        if (replacedReceipt != null) {
            media.release(List.of(replacedReceipt));   // after the flush: nothing references it any more
        }
        if (termsChanged || detailsChanged) {
            publisher.publishEvent(new ExpenseEditedEvent(planId, expenseId, userId, termsChanged));
        }
        return views.detail(planId, userId, expenseId);
    }

    /** Soft delete by the creator, the payer or the plan OWNER; blocked once a former member is involved. */
    @Transactional
    public void delete(UUID expenseId, UUID userId) {
        UUID planId = expenses.findPlanId(expenseId).orElseThrow(ExpenseService::notFound);
        PlanAccess plan = access.lockForContentChange(planId, userId);
        Expense expense = expenses.findActiveForUpdate(expenseId).orElseThrow(ExpenseService::notFound);
        requireMayChange(expense, plan);
        requireNoFormerMember(planId, expense.terms(currentShares(expenseId)).people());
        UUID receipt = expense.softDelete(clock.instant());
        if (receipt != null) {
            expenses.flush();   // the reference is gone before the media row is
            media.release(List.of(receipt));
        }
        publisher.publishEvent(new ExpenseDeletedEvent(planId, expenseId, userId, expense.details().title(),
                Money.of(expense.getAmountMinor(), expense.getCurrency())));
    }

    private List<SplitShare> currentShares(UUID expenseId) {
        return splits.findByExpenses(List.of(expenseId)).getOrDefault(expenseId, List.of()).stream()
                .map(row -> new SplitShare(row.userId(), row.shareMinor(), row.sharesWeight()))
                .toList();
    }

    static boolean mayChange(UUID createdBy, UUID paidBy, UUID userId, boolean owner) {
        return owner || createdBy.equals(userId) || paidBy.equals(userId);
    }

    private static void requireMayChange(Expense expense, PlanAccess plan) {
        if (!mayChange(expense.getCreatedBy(), expense.getPaidBy(), plan.userId(), plan.isOwner())) {
            throw new DomainException(ErrorCode.FORBIDDEN,
                    "Only the person who logged this expense, its payer or the plan owner can change it.");
        }
    }

    private void requireNoFormerMember(UUID planId, Set<UUID> people) {
        Set<UUID> former = new HashSet<>(memberships.formerMemberIds(planId));
        former.retainAll(people);
        if (!former.isEmpty()) {
            throw new DomainException(ErrorCode.EXPENSE_HAS_FORMER_MEMBER,
                    "Someone in this expense has left the plan, so its amount and split can no longer change.",
                    Map.of("userIds", List.copyOf(former)));
        }
    }

    /** {@code 422 PARTICIPANT_NOT_MEMBER} with {@code details.userIds} for anyone not ACTIVE in the plan. */
    private void requireActive(UUID planId, Set<UUID> people) {
        List<UUID> outsiders = new ArrayList<>(people);
        outsiders.removeAll(memberships.activeMemberIds(planId));
        if (!outsiders.isEmpty()) {
            throw new DomainException(ErrorCode.PARTICIPANT_NOT_MEMBER,
                    "The payer and everyone sharing the cost must be current members of the plan.",
                    Map.of("userIds", outsiders));
        }
    }

    static DomainException notFound() {
        return new DomainException(ErrorCode.EXPENSE_NOT_FOUND, "This expense does not exist.");
    }
}
