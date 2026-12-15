package com.planplaytogether.common.money;

import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.math.BigDecimal;
import java.util.Optional;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;
import net.jqwik.api.constraints.LongRange;

class FxConverterPropertiesTest {

    private final FxConverter converter = new FxConverter();

    @Provide
    Arbitrary<BigDecimal> rates() {
        return Arbitraries.bigDecimals().between(new BigDecimal("0.00000001"), new BigDecimal("100000"))
                .ofScale(8);
    }

    @Provide
    Arbitrary<String> currencies() {
        return Arbitraries.of("EUR", "USD", "JPY", "VND", "KWD", "BHD", "GBP");
    }

    @Property
    void convertedIsWithinHalfAUnitOfTheExactValue(@ForAll @LongRange(min = 1, max = 1_000_000_000L) long minor,
                                                   @ForAll("rates") BigDecimal rate,
                                                   @ForAll("currencies") String from,
                                                   @ForAll("currencies") String to) {
        if (from.equals(to)) {
            return;
        }
        BigDecimal exact = BigDecimal.valueOf(minor).multiply(rate)
                .scaleByPowerOfTen(CurrencyMinorUnits.exponentOf(to) - CurrencyMinorUnits.exponentOf(from));
        try {
            long converted = converter.convert(Money.of(minor, from), to,
                    Optional.of(FxRate.manual(rate, null))).converted().amountMinor();
            assertThat(converted).isPositive();
            assertThat(exact.subtract(BigDecimal.valueOf(converted)).abs())
                    .isLessThanOrEqualTo(new BigDecimal("0.5"));
        } catch (DomainException tooSmall) {
            assertThat(tooSmall.code()).isEqualTo(ErrorCode.AMOUNT_TOO_SMALL);
            assertThat(exact).isLessThanOrEqualTo(new BigDecimal("0.5"));
        }
    }

    @Property
    void conversionIsMonotonicInTheAmount(@ForAll @LongRange(min = 1_000, max = 1_000_000_000L) long minor,
                                          @ForAll("rates") BigDecimal rate) {
        Optional<FxRate> fx = Optional.of(FxRate.manual(rate.max(new BigDecimal("0.01")), null));
        long smaller = converter.convert(Money.of(minor, "USD"), "EUR", fx).converted().amountMinor();
        long larger = converter.convert(Money.of(minor + 1, "USD"), "EUR", fx).converted().amountMinor();

        assertThat(larger).isGreaterThanOrEqualTo(smaller);
    }
}
