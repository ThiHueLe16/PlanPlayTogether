package com.planplaytogether.common.security;

import java.security.SecureRandom;
import java.util.Base64;
import org.springframework.stereotype.Component;

/** Cryptographically random secrets: 6-digit OTP codes and 256-bit URL-safe tokens (magic links, refresh tokens). */
@Component
public class SecretGenerator {

    private static final int TOKEN_BYTES = 32;

    private final SecureRandom random = new SecureRandom();

    public String sixDigitCode() {
        return "%06d".formatted(random.nextInt(1_000_000));
    }

    public String urlSafeToken() {
        byte[] bytes = new byte[TOKEN_BYTES];
        random.nextBytes(bytes);
        return Base64.getUrlEncoder().withoutPadding().encodeToString(bytes);
    }
}
