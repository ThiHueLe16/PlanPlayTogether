package com.planplaytogether.expense;

import java.util.UUID;

/**
 * Published in the transaction of a {@code PATCH} that changed an expense (expenses moved or deleted with their event
 * are reported by {@code ItineraryEventDeleted} instead). {@code balancesChanged}: its terms (amount, currency, rate,
 * payer, split) changed, so balances may have moved. Chat sends activity signals; no SYSTEM message (edits would
 * flood the chat).
 */
public record ExpenseEditedEvent(UUID planId, UUID expenseId, UUID actorId, boolean balancesChanged) {
}
