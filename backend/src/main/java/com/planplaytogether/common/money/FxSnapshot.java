package com.planplaytogether.common.money;

import java.util.Objects;

/**
 * What an expense stores about its currency conversion, computed once at save/edit time:
 * the amount actually paid, the exact rate used, and the result in plan currency. Balances only ever read
 * {@code converted}, so later market moves cannot change history.
 */
public record FxSnapshot(Money original, FxRate rate, Money converted) {

    public FxSnapshot {
        Objects.requireNonNull(original, "original");
        Objects.requireNonNull(rate, "rate");
        Objects.requireNonNull(converted, "converted");
        // Same invariants as the schema (expenses_fx_consistent, amount checks), so a bad snapshot built by hand
        // fails here as a programming error instead of as a database constraint violation.
        boolean sameCurrency = original.currency().equals(converted.currency());
        if (sameCurrency != (rate.source() == FxRateSource.NONE)) {
            throw new IllegalArgumentException("Rate source NONE is used exactly when no conversion happens");
        }
        if (sameCurrency && !original.equals(converted)) {
            throw new IllegalArgumentException("A same-currency snapshot must not change the amount");
        }
        if (!original.isPositive() || !converted.isPositive()) {
            throw new IllegalArgumentException("Expense amounts must be > 0");
        }
    }
}
