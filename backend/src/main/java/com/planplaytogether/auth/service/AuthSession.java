package com.planplaytogether.auth.service;

import com.planplaytogether.user.UserProfile;

/** A successful sign-in or refresh: new access + refresh token for this user. Tokens are never logged. */
public record AuthSession(String accessToken, String refreshToken, long expiresInSeconds, UserProfile user,
        boolean newUser) {
}
