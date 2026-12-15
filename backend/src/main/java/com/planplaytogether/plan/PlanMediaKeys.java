package com.planplaytogether.plan;

import java.util.List;
import java.util.UUID;

/**
 * Extension point the <b>media</b> module implements: the S3 object keys of every media object of a plan
 * ({@code media_objects.plan_id}). {@code PlanPurgeJob} reads them before the hard delete (which cascades the rows
 * away) and hands them over in {@link PlanPurgedEvent}. Until media exists there are no keys.
 * <p><b>Rules for the implementer:</b> media rows of a plan are written only under
 * {@link PlanAccessGuard#lockForContentChange} (the purge holds {@code FOR UPDATE} on the plan row, so a concurrent
 * upload waits and then finds the plan gone), and a media object may only be referenced by rows of its own plan —
 * otherwise the purge of one plan fails on another plan's reference.
 */
public interface PlanMediaKeys {

    List<String> objectKeysOf(UUID planId);
}
