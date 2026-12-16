package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.ExpenseDeletedEvent;
import com.planplaytogether.expense.ExpenseEditedEvent;
import com.planplaytogether.expense.domain.Expense;
import com.planplaytogether.expense.repository.ExpenseRepository;
import com.planplaytogether.expense.repository.ExpenseSplitRepository;
import com.planplaytogether.expense.repository.SplitRow;
import com.planplaytogether.itinerary.EventExpenseLinks;
import com.planplaytogether.itinerary.EventExpenseOutcome;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Implements itinerary's {@link EventExpenseLinks}. What happens to an event's expenses when the event is deleted (contract §7): each is moved to plan level, or with
 * {@code delete} soft-deleted where the actor could delete it through {@code DELETE /expenses/{id}}.
 */
@Component
public class EventExpenseReleaser implements EventExpenseLinks {

    private final ExpenseRepository expenses;
    private final ExpenseSplitRepository splits;
    private final PlanAccessGuard access;
    private final PlanMembershipQuery memberships;
    private final MediaLibrary media;
    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public EventExpenseReleaser(ExpenseRepository expenses, ExpenseSplitRepository splits, PlanAccessGuard access,
            PlanMembershipQuery memberships, MediaLibrary media, ApplicationEventPublisher publisher, Clock clock) {
        this.expenses = expenses;
        this.splits = splits;
        this.access = access;
        this.memberships = memberships;
        this.media = media;
        this.publisher = publisher;
        this.clock = clock;
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public EventExpenseOutcome releaseExpenses(UUID planId, UUID eventId, UUID actorId, boolean delete) {
        List<Expense> linked = expenses.findActiveOfEventForUpdate(planId, eventId);
        if (linked.isEmpty()) {
            return EventExpenseOutcome.NONE;
        }
        boolean owner = delete && access.requireActiveMember(planId, actorId).isOwner();
        Set<UUID> former = delete ? memberships.formerMemberIds(planId) : Set.of();
        Map<UUID, List<SplitRow>> rows = delete
                ? splits.findByExpenses(linked.stream().map(Expense::getId).toList()) : Map.of();
        Instant now = clock.instant();
        int moved = 0;
        int deleted = 0;
        List<UUID> receipts = new ArrayList<>();
        for (Expense expense : linked) {
            if (delete && ExpenseService.mayChange(expense.getCreatedBy(), expense.getPaidBy(), actorId, owner)
                    && !involvesFormer(expense, rows.getOrDefault(expense.getId(), List.of()), former)) {
                UUID receipt = expense.softDelete(now);
                if (receipt != null) {
                    receipts.add(receipt);
                }
                publisher.publishEvent(new ExpenseDeletedEvent(planId, expense.getId(), actorId,
                        expense.details().title(), Money.of(expense.getAmountMinor(), expense.getCurrency())));
                deleted++;
            } else {
                expense.unlinkEvent(now);
                publisher.publishEvent(new ExpenseEditedEvent(planId, expense.getId(), actorId, false));
                moved++;
            }
        }
        expenses.flush();
        media.release(receipts);
        return new EventExpenseOutcome(moved, deleted);
    }

    private static boolean involvesFormer(Expense expense, List<SplitRow> rows, Set<UUID> former) {
        return former.contains(expense.getPaidBy()) || rows.stream().anyMatch(row -> former.contains(row.userId()));
    }
}
