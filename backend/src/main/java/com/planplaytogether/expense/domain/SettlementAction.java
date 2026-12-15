package com.planplaytogether.expense.domain;

/** What a party can do to a pending settlement. */
public enum SettlementAction {
    /** Creditor: "I received it" → CONFIRMED. */
    CONFIRM,
    /** Creditor: "I did not receive it" (reason required) → REJECTED. */
    REJECT,
    /** Debtor withdraws the claim while it is still pending → CANCELLED. */
    CANCEL
}
