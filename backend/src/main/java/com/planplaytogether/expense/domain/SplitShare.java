package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/**
 * One computed split row ({@code expense_splits}): what {@code userId} owes for the expense, in plan-currency minor
 * units. {@code shareMinor} may be 0 (e.g. 1 cent split three ways). {@code sharesWeight} is set only for SHARES.
 */
public record SplitShare(UUID userId, long shareMinor, Integer sharesWeight) {

    public SplitShare {
        Objects.requireNonNull(userId, "userId");
        if (shareMinor < 0) {
            throw new IllegalArgumentException("shareMinor must be >= 0");
        }
    }
}
