package com.planplaytogether.expense.service;

import com.planplaytogether.expense.repository.EventTotalRow;
import com.planplaytogether.expense.repository.ExpenseRepository;
import com.planplaytogether.itinerary.EventExpenseTotals;
import java.util.Collection;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Implements itinerary's {@link EventExpenseTotals}: per-event expense sums ({@code EventSummary.expenseTotal}). */
@Component
public class EventExpenseSums implements EventExpenseTotals {

    private final ExpenseRepository expenses;

    public EventExpenseSums(ExpenseRepository expenses) {
        this.expenses = expenses;
    }

    @Override
    public Map<UUID, Long> totalsByEvent(UUID planId, Collection<UUID> eventIds) {
        Map<UUID, Long> totals = new HashMap<>();
        if (!eventIds.isEmpty()) {
            for (EventTotalRow row : expenses.totalsByEvent(planId, eventIds)) {
                totals.put(row.eventId(), row.totalMinor());
            }
        }
        return totals;
    }
}
