package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import java.util.UUID;

/** One usable invite in {@code GET /plans/{planId}/invites}. Never contains the URL token (only its hash is stored). */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record InviteView(UUID inviteId, String joinCode, Instant expiresAt, int useCount, Integer maxUses) {
}
