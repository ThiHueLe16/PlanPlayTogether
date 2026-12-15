package com.planplaytogether.plan.service;

import java.security.SecureRandom;
import java.util.Locale;
import java.util.regex.Pattern;
import org.springframework.stereotype.Component;

/**
 * 8-character invite join codes from a 32-symbol alphabet without look-alikes (no 0/O, 1/I) — the same set as the
 * {@code plan_invites.join_code} CHECK. 32^8 ≈ 1.1 × 10^12 codes.
 */
@Component
public class JoinCodeGenerator {

    static final String ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789";
    private static final Pattern JOIN_CODE = Pattern.compile("^[A-HJ-NP-Z2-9]{8}$");

    private final SecureRandom random = new SecureRandom();

    public String next() {
        StringBuilder code = new StringBuilder(8);
        for (int i = 0; i < 8; i++) {
            code.append(ALPHABET.charAt(random.nextInt(ALPHABET.length())));
        }
        return code.toString();
    }

    /** The canonical (upper-case) join code if {@code value} looks like one, else {@code null} (then it is a URL token). */
    public String asJoinCode(String value) {
        String upper = value.strip().toUpperCase(Locale.ROOT);
        return JOIN_CODE.matcher(upper).matches() ? upper : null;
    }
}
