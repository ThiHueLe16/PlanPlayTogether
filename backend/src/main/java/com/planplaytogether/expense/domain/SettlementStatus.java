package com.planplaytogether.expense.domain;

/** Lifecycle of a settlement (column {@code settlements.status}). Only CONFIRMED reduces a pairwise balance. */
public enum SettlementStatus {
    PENDING_CONFIRMATION,
    CONFIRMED,
    REJECTED,
    CANCELLED;

    public boolean isTerminal() {
        return this != PENDING_CONFIRMATION;
    }
}
