package com.planplaytogether.plan;

import java.util.UUID;

/**
 * Published when a plan has been hard-deleted (after its 30-day restore window), in the purge transaction. Its media
 * files were queued for deletion in the same transaction ({@code MediaLibrary.releasePlanMedia}).
 */
public record PlanPurgedEvent(UUID planId) {
}
