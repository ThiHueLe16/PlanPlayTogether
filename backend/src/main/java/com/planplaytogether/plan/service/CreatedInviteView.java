package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.time.Instant;
import java.util.UUID;

/** {@code 201} answer of {@code POST /plans/{planId}/invites}; the only time the URL (with its token) is shown. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record CreatedInviteView(UUID inviteId, String url, String joinCode, Instant expiresAt, Integer maxUses) {
}
