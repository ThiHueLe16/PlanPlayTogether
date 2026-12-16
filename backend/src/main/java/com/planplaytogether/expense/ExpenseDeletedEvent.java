package com.planplaytogether.expense;

import com.planplaytogether.common.money.Money;
import java.util.UUID;

/**
 * Published in the transaction that soft-deleted an expense ({@code DELETE /expenses/{id}}, or with its deleted
 * event). Amount in plan currency. Chat posts a SYSTEM message and activity signals.
 */
public record ExpenseDeletedEvent(UUID planId, UUID expenseId, UUID actorId, String title, Money amount) {
}
