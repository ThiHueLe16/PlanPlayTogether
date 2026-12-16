package com.planplaytogether.auth.service;

import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.stereotype.Component;

/**
 * Turns what the user typed into the canonical identifier stored on challenges and users: trimmed lower-case email,
 * or an E.164 phone number with spaces, dashes, dots and parentheses removed. Anything else is
 * {@code VALIDATION_FAILED} on field {@code identifier}.
 */
@Component
public class IdentifierNormalizer {

    /**
     * Deliberately strict (applied after lower-casing): a single plain address, no quoting, comments or list
     * separators, so one identifier = one mailbox = one rate-limit key. Local part: letters, digits, {@code ._%+-},
     * no leading/trailing/double dot. Domain: LDH labels (IDNs in punycode).
     */
    private static final Pattern EMAIL = Pattern.compile(
            "^(?!\\.)(?!.*\\.\\.)[a-z0-9._%+-]{1,64}(?<!\\.)@(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\\.)+[a-z0-9-]{2,63}$");
    private static final Pattern E164 = Pattern.compile("^\\+[1-9][0-9]{6,14}$");
    private static final Pattern PHONE_SEPARATORS = Pattern.compile("[\\s().-]");
    private static final int MAX_EMAIL_LENGTH = 254;

    public String normalize(OtpChannel channel, String raw) {
        String trimmed = raw == null ? "" : raw.strip();
        return switch (channel) {
            case EMAIL -> normalizeEmail(trimmed);
            case SMS -> normalizePhone(trimmed);
        };
    }

    private static String normalizeEmail(String trimmed) {
        String email = trimmed.toLowerCase(Locale.ROOT);
        if (email.length() > MAX_EMAIL_LENGTH || !EMAIL.matcher(email).matches()) {
            throw invalid("must be a valid email address");
        }
        return email;
    }

    private static String normalizePhone(String trimmed) {
        String phone = PHONE_SEPARATORS.matcher(trimmed).replaceAll("");
        if (!E164.matcher(phone).matches()) {
            throw invalid("must be a phone number in international format, e.g. +4915112345678");
        }
        return phone;
    }

    private static DomainException invalid(String message) {
        return new DomainException(ErrorCode.VALIDATION_FAILED, "Some fields are invalid.",
                Map.of("fieldErrors", List.of(new FieldErrorDetail("identifier", message))));
    }
}
