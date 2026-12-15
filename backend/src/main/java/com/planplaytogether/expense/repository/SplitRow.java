package com.planplaytogether.expense.repository;

import java.util.UUID;

/** One {@code expense_splits} row: a participant's share in plan-currency minor units (weight only for SHARES). */
public record SplitRow(UUID expenseId, UUID userId, long shareMinor, Integer sharesWeight) {
}
