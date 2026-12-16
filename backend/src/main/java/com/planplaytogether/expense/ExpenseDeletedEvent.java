package com.planplaytogether.expense;

import com.planplaytogether.common.money.Money;
import java.util.UUID;

/**
 * Published in the transaction of {@code DELETE /expenses/{id}} (expenses deleted with their event are reported by
 * {@code ItineraryEventDeleted}). Amount in plan currency. Chat posts a SYSTEM message and activity signals.
 */
public record ExpenseDeletedEvent(UUID planId, UUID expenseId, UUID actorId, String title, Money amount) {
}
