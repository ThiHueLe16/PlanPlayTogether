package com.planplaytogether.expense;

import java.util.UUID;

/**
 * Published in the transaction that changed an expense (a {@code PATCH} that changed something, or the expense moved
 * to plan level because its event was deleted). {@code balancesChanged}: amount, payer or split changed. Chat sends
 * activity signals; no SYSTEM message (edits would flood the chat).
 */
public record ExpenseEditedEvent(UUID planId, UUID expenseId, UUID actorId, boolean balancesChanged) {
}
