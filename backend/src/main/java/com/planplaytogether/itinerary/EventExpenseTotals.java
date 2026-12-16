package com.planplaytogether.itinerary;

import java.util.Collection;
import java.util.Map;
import java.util.UUID;

/**
 * Extension point the <b>expense</b> module implements: per event, the sum of its non-deleted expenses in plan-currency
 * minor units ({@code EventSummary.expenseTotal}). Events without expenses are absent (no {@code expenseTotal}).
 */
public interface EventExpenseTotals {

    Map<UUID, Long> totalsByEvent(UUID planId, Collection<UUID> eventIds);
}
