package com.planplaytogether.common.money;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;

class FxConverterTest {

    private static final Instant AS_OF = Instant.parse("2026-12-15T16:00:00Z");
    private final FxConverter converter = new FxConverter();

    private static Optional<FxRate> manual(String rate) {
        return Optional.of(FxRate.parse(rate, FxRateSource.MANUAL, null));
    }

    @Test
    void yenIntoEuroMatchesTheContractExample() {
        // ¥3,000 at 0.0062 → 3000 × 0.0062 × 10^(2−0) = 1860 → €18.60
        FxSnapshot snapshot = converter.convert(Money.of(3000, "JPY"), "EUR",
                Optional.of(FxRate.suggested(new BigDecimal("0.0062"), AS_OF)));

        assertThat(snapshot.converted()).isEqualTo(Money.of(1860, "EUR"));
        assertThat(snapshot.original()).isEqualTo(Money.of(3000, "JPY"));
        assertThat(snapshot.rate().source()).isEqualTo(FxRateSource.SUGGESTED);
        assertThat(snapshot.rate().asOf()).isEqualTo(AS_OF);
        assertThat(snapshot.rate().toDecimalString()).isEqualTo("0.00620000");
    }

    @ParameterizedTest(name = "{0} {1} @ {2} → {3} {4}")
    @CsvSource({
            // exponent 2 → 0: €10.00 at 162.5 = ¥1,625
            "1000, EUR, 162.5,      JPY, 1625",
            // exponent 3 → 2: 1.000 KWD at 2.98 = €2.98
            "1000, KWD, 2.98,       EUR, 298",
            // exponent 2 → 3: €1.00 at 0.335 = 0.335 KWD
            "100,  EUR, 0.335,      KWD, 335",
            // exponent 0 → 0: ₩10,000 at 18.2 = ₫182,000
            "10000, KRW, 18.2,      VND, 182000",
            // exponent 2 → 2 with many decimals: $123.45 at 0.91234567 = 112.6290… → €112.63
            "12345, USD, 0.91234567, EUR, 11263"
    })
    void respectsCurrencyExponents(long minor, String from, String rate, String to, long expected) {
        assertThat(converter.convert(Money.of(minor, from), to, manual(rate)).converted())
                .isEqualTo(Money.of(expected, to));
    }

    @ParameterizedTest(name = "¥{0} @ 0.005 = {1} cents (banker's rounding)")
    @CsvSource({"5, 2", "7, 4", "9, 4", "11, 6", "3, 2"})
    void roundsHalfToEven(long yen, long expectedCents) {
        // 5 × 0.005 × 100 = 2.5 → 2 ; 7 → 3.5 → 4 ; 9 → 4.5 → 4 ; 11 → 5.5 → 6 ; 3 → 1.5 → 2
        assertThat(converter.convert(Money.of(yen, "JPY"), "EUR", manual("0.005")).converted().amountMinor())
                .isEqualTo(expectedCents);
    }

    @ParameterizedTest(name = "{0} fils @ 500 = ¥{1} (3 → 0 exponent, banker's rounding)")
    @CsvSource({"3, 2", "5, 2", "7, 4", "1000, 500"})
    void threeDecimalCurrencyIntoZeroDecimalRoundsHalfToEven(long fils, long expectedYen) {
        // 3 × 500 × 10^(0−3) = 1.5 → 2 ; 5 → 2.5 → 2 ; 7 → 3.5 → 4 ; 1 KWD → ¥500
        assertThat(converter.convert(Money.of(fils, "KWD"), "JPY", manual("500")).converted())
                .isEqualTo(Money.of(expectedYen, "JPY"));
    }

    @Test
    void oneFilsIntoYenIsTooSmall() {
        // 1 × 500 × 10^-3 = 0.5 → 0 (half to even)
        assertDomainError(() -> converter.convert(Money.of(1, "KWD"), "JPY", manual("500")),
                ErrorCode.AMOUNT_TOO_SMALL);
    }

    @Test
    void sameCurrencyNeedsNoRateAndStoresIdentitySnapshot() {
        FxSnapshot snapshot = converter.convert(Money.of(4500, "EUR"), "EUR", Optional.empty());

        assertThat(snapshot.converted()).isEqualTo(Money.of(4500, "EUR"));
        assertThat(snapshot.rate()).isEqualTo(FxRate.identity());
    }

    @Test
    void sameCurrencyWithARateIsACurrencyMismatch() {
        assertDomainError(() -> converter.convert(Money.of(4500, "EUR"), "EUR", manual("1")),
                ErrorCode.CURRENCY_MISMATCH);
    }

    @Test
    void foreignCurrencyWithoutRateRequiresOne() {
        assertDomainError(() -> converter.convert(Money.of(3000, "JPY"), "EUR", Optional.empty()),
                ErrorCode.FX_RATE_REQUIRED);
    }

    @Test
    void foreignCurrencyWithIdentityRateRequiresARealOne() {
        assertDomainError(() -> converter.convert(Money.of(3000, "JPY"), "EUR", Optional.of(FxRate.identity())),
                ErrorCode.FX_RATE_REQUIRED);
    }

    @Test
    void parsedSourceNoneOnAForeignCurrencyRequiresARealRate() {
        assertDomainError(() -> converter.convert(Money.of(3000, "JPY"), "EUR",
                Optional.of(FxRate.parse("1", FxRateSource.NONE, null))), ErrorCode.FX_RATE_REQUIRED);
    }

    @Test
    void conversionRoundingToZeroIsTooSmall() {
        // ¥1 at 0.001 → 0.1 cent → 0
        assertDomainError(() -> converter.convert(Money.of(1, "JPY"), "EUR", manual("0.001")),
                ErrorCode.AMOUNT_TOO_SMALL);
    }

    @Test
    void zeroOrNegativeOriginalIsInvalid() {
        assertDomainError(() -> converter.convert(Money.of(0, "EUR"), "EUR", Optional.empty()),
                ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> converter.convert(Money.of(-5, "JPY"), "EUR", manual("0.0062")),
                ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void resultTooLargeForLongIsRejected() {
        assertDomainError(() -> converter.convert(Money.of(Long.MAX_VALUE, "JPY"), "KWD", manual("9999999999")),
                ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void invalidPlanCurrencyIsRejected() {
        assertDomainError(() -> converter.convert(Money.of(100, "EUR"), "eur", Optional.empty()),
                ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void snapshotNeverChangesWhenMarketRateMovesLater() {
        // The stored snapshot is the only input to balances; re-converting with the stored rate is stable,
        // and a new market rate is simply a different input that is never applied to old expenses.
        FxRate stored = FxRate.suggested(new BigDecimal("0.0062"), AS_OF);
        FxSnapshot atSave = converter.convert(Money.of(3000, "JPY"), "EUR", Optional.of(stored));
        FxSnapshot replayed = converter.convert(atSave.original(), "EUR", Optional.of(atSave.rate()));
        FxSnapshot withTodaysRate = converter.convert(Money.of(3000, "JPY"), "EUR",
                Optional.of(FxRate.suggested(new BigDecimal("0.0071"), AS_OF.plusSeconds(86_400))));

        assertThat(replayed).isEqualTo(atSave);
        assertThat(atSave.converted().amountMinor()).isEqualTo(1860);
        assertThat(withTodaysRate.converted().amountMinor()).isEqualTo(2130);
    }
}
