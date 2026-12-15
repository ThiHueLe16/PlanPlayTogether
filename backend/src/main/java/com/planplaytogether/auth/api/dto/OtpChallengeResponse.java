package com.planplaytogether.auth.api.dto;

import com.planplaytogether.auth.service.IssuedOtpChallenge;
import java.time.Instant;
import java.util.UUID;

/** {@code 202} answer of {@code POST /auth/otp/request}. */
public record OtpChallengeResponse(UUID challengeId, Instant expiresAt) {

    public static OtpChallengeResponse from(IssuedOtpChallenge challenge) {
        return new OtpChallengeResponse(challenge.challengeId(), challenge.expiresAt());
    }
}
