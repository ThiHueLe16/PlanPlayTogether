package com.planplaytogether.auth.service;

import org.springframework.security.crypto.bcrypt.BCryptPasswordEncoder;
import org.springframework.stereotype.Component;

/** BCrypt for 6-digit OTP codes, which are guessable offline if a fast hash were used. */
@Component
public class OtpCodeHasher {

    private final BCryptPasswordEncoder bcrypt = new BCryptPasswordEncoder();

    public String hash(String code) {
        return bcrypt.encode(code);
    }

    public boolean matches(String code, String hash) {
        return bcrypt.matches(code, hash);
    }
}
