package com.planplaytogether.plan;

import java.util.UUID;

/** An open pairwise balance in a plan: {@code fromUserId} owes {@code toUserId} {@code amountMinor} (> 0, plan currency). */
public record PlanDebt(UUID fromUserId, UUID toUserId, long amountMinor) {
}
