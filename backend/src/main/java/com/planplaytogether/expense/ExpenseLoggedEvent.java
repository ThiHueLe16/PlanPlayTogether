package com.planplaytogether.expense;

import com.planplaytogether.common.money.Money;
import java.util.UUID;

/**
 * Published when an expense is created, in the creating transaction. Amount in plan currency. Chat posts a SYSTEM
 * message and activity signals (notifications later).
 */
public record ExpenseLoggedEvent(UUID planId, UUID expenseId, UUID actorId, String title, Money amount) {
}
