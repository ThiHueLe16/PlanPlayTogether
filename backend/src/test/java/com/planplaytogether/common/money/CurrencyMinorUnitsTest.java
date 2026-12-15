package com.planplaytogether.common.money;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import java.util.Currency;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.NullAndEmptySource;
import org.junit.jupiter.params.provider.ValueSource;

class CurrencyMinorUnitsTest {

    /** Frozen: changing any of these would re-value stored amounts. */
    @ParameterizedTest(name = "{0} has {1} minor digits")
    @CsvSource({"EUR,2", "USD,2", "GBP,2", "VND,0", "JPY,0", "KRW,0", "ISK,0", "CLP,0", "KWD,3", "BHD,3", "TND,3",
            "OMR,3", "JOD,3"})
    void knowsExponents(String code, int exponent) {
        assertThat(CurrencyMinorUnits.exponentOf(code)).isEqualTo(exponent);
    }

    @ParameterizedTest(name = "rejects \"{0}\"")
    @NullAndEmptySource
    @ValueSource(strings = {"eur", "EURO", "EU", "ABC", " EU", "XAU", "XXX", "XTS", "DEM", "ESP", "CLF", "USN",
            "BOV"})
    void rejectsUnknownLowercaseRetiredOrFundCodes(String code) {
        assertDomainError(() -> CurrencyMinorUnits.exponentOf(code), ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> CurrencyMinorUnits.requireValid(code), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void allowlistAgreesWithIso4217AsShippedInTheJdk() {
        // Guards typos in the table; the table (not the JDK) stays the source of truth at runtime.
        for (String code : CurrencyMinorUnits.supportedCodes()) {
            assertThat(CurrencyMinorUnits.exponentOf(code))
                    .as(code)
                    .isEqualTo(Currency.getInstance(code).getDefaultFractionDigits());
        }
    }
}
