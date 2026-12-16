package com.planplaytogether.plan;

import java.util.UUID;

/**
 * Published when a plan is soft-deleted (by its owner, or when the last member leaves), in that transaction. Chat
 * signals {@code PLAN_DELETED} and drops every subscription to the plan. A restore needs no event: clients
 * resubscribe when they open the plan again.
 */
public record PlanDeletedEvent(UUID planId, UUID actorId) {
}
