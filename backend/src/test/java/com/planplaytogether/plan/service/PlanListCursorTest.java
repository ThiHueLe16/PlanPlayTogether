package com.planplaytogether.plan.service;

import static com.planplaytogether.plan.service.PlanRulesTestSupport.expectFieldError;
import static org.assertj.core.api.Assertions.assertThat;

import java.nio.charset.StandardCharsets;
import java.time.Instant;
import java.util.Base64;
import java.util.UUID;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.junit.jupiter.api.Test;

class PlanListCursorTest {

    @Test
    void roundTripsIncludingNanoseconds() {
        PlanListCursor cursor = new PlanListCursor(Instant.parse("2026-12-15T10:11:12.123456789Z"), UUID.randomUUID());
        assertThat(PlanListCursor.decode(cursor.encode())).isEqualTo(cursor);
    }

    @Test
    void roundTripsInstantsBeforeTheEpoch() {
        PlanListCursor cursor = new PlanListCursor(Instant.parse("1969-12-31T23:59:59.5Z"), UUID.randomUUID());
        assertThat(PlanListCursor.decode(cursor.encode())).isEqualTo(cursor);
    }

    @Test
    void encodedCursorIsUrlSafe() {
        String encoded = new PlanListCursor(Instant.now(), UUID.randomUUID()).encode();
        assertThat(encoded).matches("[A-Za-z0-9_-]+");
    }

    @ParameterizedTest
    @ValueSource(strings = {"!!!", "abc", "MTIz", "bm90OmE6Y3Vyc29y"})
    void malformedCursorsAreFieldErrors(String cursor) {
        expectFieldError(() -> PlanListCursor.decode(cursor), "cursor");
    }

    @Test
    void wrongNumberOfPartsOrBadUuidAreFieldErrors() {
        expectFieldError(() -> PlanListCursor.decode(encode("1:2")), "cursor");
        expectFieldError(() -> PlanListCursor.decode(encode("1:2:not-a-uuid")), "cursor");
        expectFieldError(() -> PlanListCursor.decode(encode("1:2:" + UUID.randomUUID() + ":x")), "cursor");
        String full = new PlanListCursor(Instant.now(), UUID.randomUUID()).encode();
        expectFieldError(() -> PlanListCursor.decode(full.substring(0, full.length() - 5)), "cursor");
    }

    private static String encode(String raw) {
        return Base64.getUrlEncoder().withoutPadding().encodeToString(raw.getBytes(StandardCharsets.UTF_8));
    }
}
