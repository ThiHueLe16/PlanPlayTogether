package com.planplaytogether.plan;

import java.time.Instant;
import java.util.UUID;

/** Published when someone joins (or rejoins) a plan through an invite, in the joining transaction. */
public record MemberJoinedEvent(UUID planId, UUID userId, Instant joinedAt) {
}
