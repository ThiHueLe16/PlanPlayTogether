package com.planplaytogether.plan;

import java.util.List;
import java.util.UUID;

/**
 * Published when a plan has been hard-deleted (after its 30-day restore window), in the purge transaction. The media
 * module listens (after commit, via the event publication registry, so it is retried) and deletes
 * {@code objectKeys} from S3. Never contains pre-signed URLs.
 */
public record PlanPurgedEvent(UUID planId, List<String> objectKeys) {
}
