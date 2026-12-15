package com.planplaytogether.plan.repository;

import java.time.Instant;
import java.util.UUID;

/** A soft-deleted plan the user can still restore ({@code GET /plans/deleted}). */
public record DeletedPlanRow(UUID id, String title, Instant deletedAt, Instant purgeAfter) {
}
