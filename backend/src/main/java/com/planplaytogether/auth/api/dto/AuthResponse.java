package com.planplaytogether.auth.api.dto;

import com.fasterxml.jackson.annotation.JsonProperty;
import com.planplaytogether.auth.service.AuthSession;
import com.planplaytogether.user.UserProfile;

/** The contract's {@code AuthResponse} (§3); {@code expiresIn} is the access-token lifetime in seconds. */
public record AuthResponse(
        String accessToken,
        String refreshToken,
        long expiresIn,
        UserProfile user,
        @JsonProperty("isNewUser") boolean isNewUser) {

    public static AuthResponse from(AuthSession session) {
        return new AuthResponse(session.accessToken(), session.refreshToken(), session.expiresInSeconds(),
                session.user(), session.newUser());
    }
}
