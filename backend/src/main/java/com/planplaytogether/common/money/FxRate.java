package com.planplaytogether.common.money;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;
import java.util.regex.Pattern;

/**
 * An exchange rate as stored on an expense ({@code NUMERIC(18,8)}): 1 unit of the original currency = {@code value}
 * units of the plan currency. Exact decimal (never double); always normalised to scale 8.
 *
 * <p>Rules: value &gt; 0 with at most 10 integer digits and 8 decimals (more decimals are rejected rather than
 * silently rounded, so the stored snapshot is exactly what the user saw); {@code NONE} means "same currency" and
 * requires exactly 1 and no date; {@code SUGGESTED} must carry the provider's {@code asOf}; {@code MANUAL} may
 * carry one. Provider rates with more decimals go through {@link #fromProvider}.
 */
public record FxRate(BigDecimal value, FxRateSource source, Instant asOf) {

    public static final int SCALE = 8;
    private static final int MAX_INTEGER_DIGITS = 10;
    /** Plain decimal only: no sign, no exponent, no grouping. Matches the contract's "decimal string". */
    private static final Pattern DECIMAL_STRING = Pattern.compile("^\\d{1,10}(\\.\\d{1,8})?$");

    public FxRate {
        Objects.requireNonNull(source, "source");
        value = normalise(value);
        if (source == FxRateSource.NONE && (value.compareTo(BigDecimal.ONE) != 0 || asOf != null)) {
            throw invalid("A same-currency rate must be exactly 1 and carries no date.", value.toPlainString());
        }
        if (source == FxRateSource.SUGGESTED && asOf == null) {
            throw invalid("A suggested rate must say when it was valid (asOf).", value.toPlainString());
        }
    }

    /** Rate for an expense paid in the plan currency itself. */
    public static FxRate identity() {
        return new FxRate(BigDecimal.ONE, FxRateSource.NONE, null);
    }

    /** The rate fetched from the provider, accepted unchanged by the user. */
    public static FxRate suggested(BigDecimal value, Instant asOf) {
        return new FxRate(value, FxRateSource.SUGGESTED, asOf);
    }

    /**
     * A rate as fetched from the FX provider, which may carry more than 8 decimals (e.g. VND→KWD ≈ 0.0000121348).
     * Rounded HALF_EVEN to the storable scale; this is the value {@code /fx/suggested-rate} returns, so the client
     * echoes back exactly what can be stored. A rate that rounds to 0 is rejected — the client then asks for a
     * manual rate.
     */
    public static FxRate fromProvider(BigDecimal raw, Instant asOf) {
        if (raw == null) {
            throw invalid("Exchange rate is required.", "null");
        }
        return suggested(raw.setScale(SCALE, RoundingMode.HALF_EVEN), asOf);
    }

    /** A rate the user typed or edited; {@code asOf} is optional. */
    public static FxRate manual(BigDecimal value, Instant asOf) {
        return new FxRate(value, FxRateSource.MANUAL, asOf);
    }

    /** Parses the contract's decimal string (e.g. {@code "0.0062"}) — rejects signs, exponents and junk. */
    public static FxRate parse(String rate, FxRateSource source, Instant asOf) {
        if (rate == null || !DECIMAL_STRING.matcher(rate).matches()) {
            throw invalid("Exchange rate must be a decimal string with up to 8 decimals, e.g. \"0.0062\".",
                    String.valueOf(rate));
        }
        return new FxRate(new BigDecimal(rate), source, asOf);
    }

    /** The rate as sent over JSON: always 8 decimals, e.g. {@code "0.00620000"}. */
    public String toDecimalString() {
        return value.toPlainString();
    }

    private static BigDecimal normalise(BigDecimal raw) {
        if (raw == null) {
            throw invalid("Exchange rate is required.", "null");
        }
        if (raw.signum() <= 0) {
            throw invalid("Exchange rate must be greater than 0.", raw.toPlainString());
        }
        BigDecimal stripped = raw.stripTrailingZeros();
        if (stripped.scale() > SCALE) {
            throw invalid("Exchange rate can have at most 8 decimals.", raw.toPlainString());
        }
        if (stripped.precision() - stripped.scale() > MAX_INTEGER_DIGITS) {
            throw invalid("Exchange rate is too large.", raw.toPlainString());
        }
        return stripped.setScale(SCALE);
    }

    private static DomainException invalid(String message, String rate) {
        Map<String, Object> details = new HashMap<>();
        details.put("rate", rate);
        return new DomainException(ErrorCode.VALIDATION_FAILED, message, details);
    }
}
