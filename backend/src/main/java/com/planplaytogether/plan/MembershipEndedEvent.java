package com.planplaytogether.plan;

import java.time.Instant;
import java.util.UUID;

/**
 * Published when a member leaves ({@code removed = false}, actor = the member) or is removed by the owner
 * ({@code removed = true}), in that transaction. Chat drops their plan subscriptions.
 */
public record MembershipEndedEvent(UUID planId, UUID userId, UUID actorId, boolean removed, Instant at) {
}
