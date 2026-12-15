package com.planplaytogether.common.money;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import java.math.BigDecimal;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;

class FxRateTest {

    private static final Instant AS_OF = Instant.parse("2026-12-15T16:00:00Z");

    @Test
    void normalisesToEightDecimalsForStorageAndJson() {
        FxRate rate = FxRate.parse("0.0062", FxRateSource.MANUAL, null);

        assertThat(rate.value()).isEqualByComparingTo("0.0062");
        assertThat(rate.value().scale()).isEqualTo(8);
        assertThat(rate.toDecimalString()).isEqualTo("0.00620000");
    }

    @Test
    void identityIsExactlyOneWithSourceNone() {
        FxRate identity = FxRate.identity();

        assertThat(identity.value()).isEqualByComparingTo(BigDecimal.ONE);
        assertThat(identity.source()).isEqualTo(FxRateSource.NONE);
        assertThat(identity.asOf()).isNull();
    }

    @Test
    void suggestedRateKeepsProviderTimestampAndManualMayOmitIt() {
        assertThat(FxRate.suggested(new BigDecimal("162.5"), AS_OF).asOf()).isEqualTo(AS_OF);
        assertThat(FxRate.manual(new BigDecimal("162.5"), null).asOf()).isNull();
    }

    @Test
    void suggestedRateWithoutAsOfIsRejected() {
        assertDomainError(() -> FxRate.suggested(new BigDecimal("0.0062"), null), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void sourceNoneMustBeOne() {
        assertDomainError(() -> new FxRate(new BigDecimal("1.1"), FxRateSource.NONE, null),
                ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void sourceNoneCarriesNoDate() {
        assertDomainError(() -> new FxRate(BigDecimal.ONE, FxRateSource.NONE, AS_OF), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void providerRatesAreRoundedHalfEvenToEightDecimals() {
        // VND→KWD ≈ 0.0000121348 → 0.00001213 ; …125 tie → even
        assertThat(FxRate.fromProvider(new BigDecimal("0.0000121348"), AS_OF).toDecimalString())
                .isEqualTo("0.00001213");
        assertThat(FxRate.fromProvider(new BigDecimal("0.000000125"), AS_OF).toDecimalString())
                .isEqualTo("0.00000012");
        assertThat(FxRate.fromProvider(new BigDecimal("0.0062"), AS_OF).source()).isEqualTo(FxRateSource.SUGGESTED);
    }

    @Test
    void providerRateRoundingToZeroOrMissingIsRejected() {
        assertDomainError(() -> FxRate.fromProvider(new BigDecimal("0.000000004"), AS_OF),
                ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> FxRate.fromProvider(null, AS_OF), ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> FxRate.fromProvider(new BigDecimal("0.0062"), null), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void trailingZerosBeyondEightDecimalsAreFine() {
        assertThat(FxRate.manual(new BigDecimal("0.006200000000"), null).toDecimalString()).isEqualTo("0.00620000");
    }

    @Test
    void moreThanEightSignificantDecimalsAreRejectedNotRounded() {
        assertDomainError(() -> FxRate.manual(new BigDecimal("0.000000001"), null), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void largestStorableRateIsAcceptedAndOneMoreDigitIsNot() {
        assertThat(FxRate.parse("9999999999.99999999", FxRateSource.MANUAL, null).value())
                .isEqualByComparingTo("9999999999.99999999");
        assertDomainError(() -> FxRate.manual(new BigDecimal("10000000000"), null), ErrorCode.VALIDATION_FAILED);
    }

    @ParameterizedTest(name = "rejects \"{0}\"")
    @NullAndEmptySource
    @ValueSource(strings = {"0", "0.00000000", "-1", "+1", "1e-3", "1E5", "0,0062", ".5", "5.", "abc", " 1",
            "1.123456789"})
    void parseRejectsAnythingButAPositivePlainDecimal(String raw) {
        assertDomainError(() -> FxRate.parse(raw, FxRateSource.MANUAL, null), ErrorCode.VALIDATION_FAILED);
    }
}
