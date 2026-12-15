package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/**
 * "{@code debtor} owes {@code creditor} {@code amountMinor}" from expense splits — one row of the balance
 * aggregate {@code SELECT user_id, paid_by, SUM(share_minor) … WHERE user_id <> paid_by GROUP BY 1, 2}.
 */
public record DebtEdge(UUID debtor, UUID creditor, long amountMinor) {

    public DebtEdge {
        Objects.requireNonNull(debtor, "debtor");
        Objects.requireNonNull(creditor, "creditor");
        if (debtor.equals(creditor)) {
            throw new IllegalArgumentException("A person cannot owe themselves (payer's own share is not a debt)");
        }
        if (amountMinor < 0) {
            throw new IllegalArgumentException("amountMinor must be >= 0");
        }
    }
}
