package com.planplaytogether.user.service;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.ValueSource;

class HandleNormalizerTest {

    private final HandleNormalizer normalizer = new HandleNormalizer();

    @ParameterizedTest
    @CsvSource({
            "anna_s,        anna_s",
            "'  Anna.S_99 ', anna.s_99",
            "abc,           abc",
            "abcdefghijklmnopqrstuvwxyz0123, abcdefghijklmnopqrstuvwxyz0123"
    })
    void handlesAreTrimmedLowerCasedAndAccepted(String raw, String expected) {
        assertThat(normalizer.normalize(raw)).isEqualTo(expected);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "  ", "ab", "abcdefghijklmnopqrstuvwxyz01234", "anna-s", "anna s", "anna@s", "änna",
            "anna!", "Kate"})
    void invalidHandlesAreRejected(String raw) {
        assertDomainError(() -> normalizer.normalize(raw), ErrorCode.VALIDATION_FAILED);
    }
}
