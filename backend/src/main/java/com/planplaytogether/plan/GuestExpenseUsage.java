package com.planplaytogether.plan;

import java.util.UUID;

/**
 * Extension point the <b>expense</b> module implements (it depends on plan): whether a guest may be removed. Called
 * while the plan row is locked {@code FOR UPDATE}, so no expense naming the guest can be added meanwhile (expense
 * writes take {@link PlanAccessGuard#lockForContentChange} first).
 */
public interface GuestExpenseUsage {

    /** Non-deleted expenses of the plan that name the person as payer or participant. */
    long expensesInvolving(UUID planId, UUID userId);
}
