package com.planplaytogether.user.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.util.List;
import java.util.Locale;
import java.util.Map;
import java.util.regex.Pattern;
import org.springframework.stereotype.Component;

/**
 * Handle rules (contract §4): trimmed and lower-cased, then 3–30 chars of {@code [a-z0-9_.]}. Matches the
 * {@code users_handle_format} CHECK, so the database never sees an invalid handle.
 * Invalid → {@code VALIDATION_FAILED} on field {@code handle}.
 */
@Component
public class HandleNormalizer {

    private static final Pattern HANDLE = Pattern.compile("^[a-z0-9_.]{3,30}$");

    public String normalize(String raw) {
        String trimmed = raw == null ? "" : raw.strip();
        // ASCII check before lower-casing: e.g. the Kelvin sign U+212A would otherwise fold to 'k'.
        boolean ascii = trimmed.chars().allMatch(c -> c < 128);
        String handle = trimmed.toLowerCase(Locale.ROOT);
        if (!ascii || !HANDLE.matcher(handle).matches()) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "Some fields are invalid.",
                    Map.of("fieldErrors", List.of(new FieldErrorDetail("handle",
                            "must be 3–30 characters: letters, digits, '_' or '.'"))));
        }
        return handle;
    }
}
