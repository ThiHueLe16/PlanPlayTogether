package com.planplaytogether.common.pagination;

import com.planplaytogether.common.error.DomainException;
import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;

/**
 * Keyset position for lists ordered by (instant DESC, id): the last row's values, encoded as an opaque base64url string.
 * Used by "my plans" (joined_at, plan_id) and the expense list (created_at, id).
 */
public record InstantIdCursor(Instant at, UUID id) {

    public String encode() {
        String raw = at.getEpochSecond() + ":" + at.getNano() + ":" + id;
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.getBytes(StandardCharsets.UTF_8));
    }

    /** @throws DomainException {@code VALIDATION_FAILED} (field {@code cursor}) for anything not produced by {@link #encode}. */
    public static InstantIdCursor decode(String cursor) {
        try {
            String[] parts = new String(Base64.getUrlDecoder().decode(cursor), StandardCharsets.UTF_8).split(":");
            if (parts.length != 3 || parts[2].length() != 36) {   // UUID.fromString also accepts shortened forms
                throw new IllegalArgumentException("malformed cursor");
            }
            return new InstantIdCursor(Instant.ofEpochSecond(Long.parseLong(parts[0]), Long.parseLong(parts[1])),
                    UUID.fromString(parts[2]));
        } catch (RuntimeException ex) {
            throw DomainException.invalidField("cursor", "is not a valid cursor");
        }
    }
}
