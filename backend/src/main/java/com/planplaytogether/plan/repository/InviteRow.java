package com.planplaytogether.plan.repository;

import java.time.Instant;
import java.util.UUID;

/** A usable invite as listed to members; never carries the token (only its hash is stored). */
public record InviteRow(UUID id, String joinCode, Instant expiresAt, int useCount, Integer maxUses) {
}
