package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/** A netted, non-zero pairwise balance: {@code debtor} currently owes {@code creditor} {@code amountMinor} (&gt; 0). */
public record PairBalance(UUID debtor, UUID creditor, long amountMinor) {

    public PairBalance {
        Objects.requireNonNull(debtor, "debtor");
        Objects.requireNonNull(creditor, "creditor");
        if (amountMinor <= 0) {
            throw new IllegalArgumentException("A pair balance is only reported when it is > 0");
        }
    }
}
