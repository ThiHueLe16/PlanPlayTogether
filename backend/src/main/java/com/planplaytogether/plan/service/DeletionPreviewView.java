package com.planplaytogether.plan.service;

import java.util.List;

/** {@code GET /plans/{planId}/deletion-preview}: what deleting the plan takes away, shown on the confirm screen. */
public record DeletionPreviewView(long eventCount, long photoCount, long expenseCount, long messageCount,
        List<PlanDebtView> openBalances) {
}
