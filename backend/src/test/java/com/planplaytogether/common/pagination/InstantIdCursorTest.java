package com.planplaytogether.common.pagination;

import static com.planplaytogether.common.error.DomainAssertions.assertFieldError;
import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.junit.jupiter.api.Test;

class InstantIdCursorTest {

    @Test
    void roundTripsIncludingNanoseconds() {
        InstantIdCursor cursor = new InstantIdCursor(Instant.parse("2026-12-15T10:11:12.123456789Z"), UUID.randomUUID());
        assertThat(InstantIdCursor.decode(cursor.encode())).isEqualTo(cursor);
    }

    @Test
    void roundTripsInstantsBeforeTheEpoch() {
        InstantIdCursor cursor = new InstantIdCursor(Instant.parse("1969-12-31T23:59:59.5Z"), UUID.randomUUID());
        assertThat(InstantIdCursor.decode(cursor.encode())).isEqualTo(cursor);
    }

    @Test
    void encodedCursorIsUrlSafe() {
        String encoded = new InstantIdCursor(Instant.now(), UUID.randomUUID()).encode();
        assertThat(encoded).matches("[A-Za-z0-9_-]+");
    }

    @ParameterizedTest
    @ValueSource(strings = {"!!!", "abc", "MTIz", "bm90OmE6Y3Vyc29y"})
    void malformedCursorsAreFieldErrors(String cursor) {
        assertFieldError(() -> InstantIdCursor.decode(cursor), "cursor");
    }

    @Test
    void wrongNumberOfPartsOrBadUuidAreFieldErrors() {
        assertFieldError(() -> InstantIdCursor.decode(encode("1:2")), "cursor");
        assertFieldError(() -> InstantIdCursor.decode(encode("1:2:not-a-uuid")), "cursor");
        assertFieldError(() -> InstantIdCursor.decode(encode("1:2:" + UUID.randomUUID() + ":x")), "cursor");
        String full = new InstantIdCursor(Instant.now(), UUID.randomUUID()).encode();
        assertFieldError(() -> InstantIdCursor.decode(full.substring(0, full.length() - 5)), "cursor");
    }

    private static String encode(String raw) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.getBytes(StandardCharsets.UTF_8));
    }
}
