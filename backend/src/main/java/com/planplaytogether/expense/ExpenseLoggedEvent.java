package com.planplaytogether.expense;

import com.planplaytogether.common.money.Money;
import java.util.UUID;

/**
 * Published when an expense is created, in the creating transaction. Amount in plan currency. The chat module will
 * listen and post a SYSTEM message (notifications later); until a listener exists, expenses logged now get none.
 */
public record ExpenseLoggedEvent(UUID planId, UUID expenseId, UUID actorId, String title, Money amount) {
}
