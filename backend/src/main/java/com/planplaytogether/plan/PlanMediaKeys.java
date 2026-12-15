package com.planplaytogether.plan;

import java.util.List;
import java.util.UUID;

/**
 * Extension point the <b>media</b> module implements: the S3 object keys of every media object of a plan
 * ({@code media_objects.plan_id}). {@code PlanPurgeJob} reads them before the hard delete (which cascades the rows
 * away) and hands them over in {@link PlanPurgedEvent}. Until media exists there are no keys.
 */
public interface PlanMediaKeys {

    List<String> objectKeysOf(UUID planId);
}
