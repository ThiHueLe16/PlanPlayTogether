package com.planplaytogether.plan;

import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.UUID;

/**
 * Extension point the <b>expense</b> module implements (it depends on plan, so plan cannot call it directly without
 * a module cycle). Until an implementation exists, plan treats every balance as zero.
 * <p><b>Rule for the implementer:</b> leave/remove check {@link #openBalances} while holding a row lock on the plan.
 * Expense and settlement writes must therefore start with {@link PlanAccessGuard#lockForContentChange}
 * ({@code FOR SHARE} on the plan row) before they verify that payer/participants are ACTIVE, or a member could leave
 * with a balance created between the check and the commit.
 */
public interface PlanBalances {

    /** The member's overall net per plan (+ owed to them), minor units of each plan's currency; absent = 0. */
    Map<UUID, Long> netByPlan(UUID userId, Collection<UUID> planIds);

    /**
     * Every non-zero pairwise balance of the member in the plan, plus every counterparty of a settlement still
     * pending with them (a confirmation would create a balance after they left); empty = may leave / be removed.
     */
    List<OpenBalance> openBalances(UUID planId, UUID userId);

    /** Every open pairwise balance of the plan, each pair once in the direction of the debt (deletion preview). */
    List<PlanDebt> openDebts(UUID planId);
}
