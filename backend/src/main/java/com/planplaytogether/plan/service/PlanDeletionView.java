package com.planplaytogether.plan.service;

import java.time.Instant;

/** {@code 200} answer of {@code DELETE /plans/{planId}}: restorable until {@code purgeAfter}. */
public record PlanDeletionView(Instant deletedAt, Instant purgeAfter) {
}
