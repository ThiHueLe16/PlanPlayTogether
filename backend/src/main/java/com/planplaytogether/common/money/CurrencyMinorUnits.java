package com.planplaytogether.common.money;

import static java.util.Map.entry;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.util.Map;
import java.util.Set;

/**
 * The currencies this app accepts and their minor-unit exponents (EUR 2, JPY 0, KWD 3).
 *
 * <p>A fixed allowlist on purpose: stored {@code amount_minor} values are only meaningful while the exponent never
 * changes, so it must not depend on the JDK's currency data (which also accepts retired codes such as DEM and fund
 * codes such as CLF). The same table must be mirrored by the iOS {@code CurrencyMinorUnits}. Adding a currency is
 * safe; changing an existing exponent never is (it would re-value stored amounts).
 */
public final class CurrencyMinorUnits {

    private static final Map<String, Integer> EXPONENTS = Map.ofEntries(
            // Europe
            entry("EUR", 2), entry("GBP", 2), entry("CHF", 2), entry("SEK", 2), entry("NOK", 2), entry("DKK", 2),
            entry("PLN", 2), entry("CZK", 2), entry("HUF", 2), entry("RON", 2), entry("BGN", 2), entry("ISK", 0),
            entry("TRY", 2),
            // Americas
            entry("USD", 2), entry("CAD", 2), entry("MXN", 2), entry("BRL", 2), entry("CLP", 0), entry("COP", 2),
            entry("ARS", 2), entry("PEN", 2),
            // Asia-Pacific
            entry("JPY", 0), entry("KRW", 0), entry("VND", 0), entry("CNY", 2), entry("HKD", 2), entry("TWD", 2),
            entry("SGD", 2), entry("THB", 2), entry("MYR", 2), entry("IDR", 2), entry("PHP", 2), entry("INR", 2),
            entry("AUD", 2), entry("NZD", 2),
            // Middle East & Africa
            entry("AED", 2), entry("SAR", 2), entry("QAR", 2), entry("ILS", 2), entry("EGP", 2), entry("ZAR", 2),
            entry("MAD", 2), entry("KWD", 3), entry("BHD", 3), entry("OMR", 3), entry("JOD", 3), entry("TND", 3));

    private CurrencyMinorUnits() {
    }

    /** Returns the number of minor-unit digits of {@code currencyCode}, or throws {@code VALIDATION_FAILED}. */
    public static int exponentOf(String currencyCode) {
        Integer exponent = currencyCode == null ? null : EXPONENTS.get(currencyCode);
        if (exponent == null) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED,
                    "'" + currencyCode + "' is not a supported currency.",
                    Map.of("currency", String.valueOf(currencyCode)));
        }
        return exponent;
    }

    /** Returns {@code currencyCode} unchanged if supported, else throws {@code VALIDATION_FAILED}. */
    public static String requireValid(String currencyCode) {
        exponentOf(currencyCode);
        return currencyCode;
    }

    /** All supported codes (for the plan currency picker / contract docs). */
    public static Set<String> supportedCodes() {
        return EXPONENTS.keySet();
    }
}
