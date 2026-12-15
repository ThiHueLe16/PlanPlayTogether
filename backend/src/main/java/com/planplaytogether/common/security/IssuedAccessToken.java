package com.planplaytogether.common.security;

/** A freshly signed access token and its lifetime in seconds (the contract's {@code expiresIn}). */
public record IssuedAccessToken(String token, long expiresInSeconds) {
}
