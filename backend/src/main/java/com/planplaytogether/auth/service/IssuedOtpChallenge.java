package com.planplaytogether.auth.service;

import java.time.Instant;
import java.util.UUID;

/** A challenge that was created and sent. */
public record IssuedOtpChallenge(UUID challengeId, Instant expiresAt) {
}
