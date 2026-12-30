package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/**
 * One person's raw money sums in a plan, in plan-currency minor units: their shares of non-deleted expenses, what
 * they paid for non-deleted expenses, and the CONFIRMED settlements they sent and received.
 */
public record PersonTotals(UUID userId, long shareMinor, long paidMinor, long sentMinor, long receivedMinor) {

    public PersonTotals {
        Objects.requireNonNull(userId, "userId");
        if (shareMinor < 0 || paidMinor < 0 || sentMinor < 0 || receivedMinor < 0) {
            throw new IllegalArgumentException("Spending sums are never negative");
        }
    }

    public static PersonTotals none(UUID userId) {
        return new PersonTotals(userId, 0, 0, 0, 0);
    }
}
