package com.planplaytogether.plan;

import java.time.Instant;
import java.util.UUID;

/** Published when a member adds a guest to a plan, in that transaction. */
public record GuestAddedEvent(UUID planId, UUID guestId, UUID actorId, Instant at) {
}
