package com.planplaytogether.common.security;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code ppt.jwt.*}: HMAC secret (at least 32 bytes, else startup fails) and token lifetimes.
 * Access tokens are short-lived JWTs; refresh tokens are opaque and rotated by the auth module.
 */
@ConfigurationProperties("ppt.jwt")
public record JwtProperties(String secret, Duration accessTokenTtl, Duration refreshTokenTtl) {
}
