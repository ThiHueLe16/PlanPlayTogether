package com.planplaytogether.common.security;

import java.time.Instant;
import java.util.UUID;

/** A valid access token's subject and expiry. */
public record VerifiedAccessToken(UUID userId, Instant expiresAt) {
}
