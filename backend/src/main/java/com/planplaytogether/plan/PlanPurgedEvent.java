package com.planplaytogether.plan;

import java.util.List;
import java.util.UUID;

/**
 * Published when a plan has been hard-deleted (after its 30-day restore window), in the purge transaction. The media
 * module listens (after commit, via the event publication registry, so it is retried) and deletes
 * {@code objectKeys} from S3. Never contains pre-signed URLs.
 * <p>The registry records a publication only for listeners that exist when it is published, and the media rows are
 * gone by then: whoever implements {@link PlanMediaKeys} must ship the {@code @ApplicationModuleListener} for this
 * event with it, or the keys are lost.
 */
public record PlanPurgedEvent(UUID planId, List<String> objectKeys) {
}
