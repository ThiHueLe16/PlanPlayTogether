package com.planplaytogether.plan.service;

import java.time.Instant;
import java.util.UUID;

/** One entry of {@code GET /plans/deleted}. */
public record DeletedPlanView(UUID id, String title, Instant deletedAt, Instant purgeAfter) {
}
