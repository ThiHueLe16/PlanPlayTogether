package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/**
 * A CONFIRMED settlement total: {@code from} paid {@code to} {@code amountMinor}. Only confirmed settlements reduce
 * a pair; pending, rejected and cancelled ones are never passed in.
 */
public record ConfirmedPayment(UUID from, UUID to, long amountMinor) {

    public ConfirmedPayment {
        Objects.requireNonNull(from, "from");
        Objects.requireNonNull(to, "to");
        if (from.equals(to)) {
            throw new IllegalArgumentException("A settlement needs two different people");
        }
        if (amountMinor < 0) {
            throw new IllegalArgumentException("amountMinor must be >= 0");
        }
    }
}
