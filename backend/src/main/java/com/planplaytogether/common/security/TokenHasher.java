package com.planplaytogether.common.security;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.util.HexFormat;
import org.springframework.stereotype.Component;

/**
 * SHA-256 (hex) of high-entropy secrets — magic-link and refresh tokens — so the database never holds them in a
 * usable form. A fast hash is fine here because the inputs are 256-bit random; low-entropy OTP codes use
 * the auth module's BCrypt hasher instead.
 */
@Component
public class TokenHasher {

    public String sha256Hex(String value) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            return HexFormat.of().formatHex(digest.digest(value.getBytes(StandardCharsets.UTF_8)));
        } catch (NoSuchAlgorithmException ex) {
            throw new IllegalStateException("SHA-256 is required by every JVM", ex);
        }
    }
}
