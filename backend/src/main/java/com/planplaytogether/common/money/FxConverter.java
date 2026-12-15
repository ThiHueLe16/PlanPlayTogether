package com.planplaytogether.common.money;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;

/**
 * Builds the FX snapshot of an expense. Pure and stateless.
 *
 * <pre>converted = round_HALF_EVEN(originalMinor × rate × 10^(planExponent − originalExponent))</pre>
 *
 * Example: ¥3,000 at 0.0062 into EUR = 3000 × 0.0062 × 10^(2−0) = 1860 → €18.60.
 *
 * <p>Rate rules (contract §8): same currency ⇒ no rate may be sent ({@code CURRENCY_MISMATCH}) and the snapshot
 * uses rate 1 / {@code NONE}; different currency ⇒ a {@code SUGGESTED} or {@code MANUAL} rate is required
 * ({@code FX_RATE_REQUIRED}); a conversion that rounds to 0 fails with {@code AMOUNT_TOO_SMALL}.
 */
public final class FxConverter {

    public FxSnapshot convert(Money original, String planCurrency, Optional<FxRate> requestedRate) {
        Objects.requireNonNull(original, "original");
        Objects.requireNonNull(requestedRate, "requestedRate");
        String target = CurrencyMinorUnits.requireValid(planCurrency);
        if (!original.isPositive()) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "The amount paid must be greater than 0.",
                    Map.of("amountMinor", original.amountMinor()));
        }

        if (original.currency().equals(target)) {
            if (requestedRate.isPresent()) {
                throw new DomainException(ErrorCode.CURRENCY_MISMATCH,
                        "No exchange rate is needed: the expense is already in " + target + ".",
                        Map.of("currency", target));
            }
            return new FxSnapshot(original, FxRate.identity(), original);
        }

        FxRate rate = requestedRate.orElseThrow(() -> new DomainException(ErrorCode.FX_RATE_REQUIRED,
                "Enter the exchange rate from " + original.currency() + " to " + target + ".",
                Map.of("from", original.currency(), "to", target)));
        if (rate.source() == FxRateSource.NONE) {
            throw new DomainException(ErrorCode.FX_RATE_REQUIRED,
                    "A " + original.currency() + "→" + target + " expense needs a suggested or manual rate.",
                    Map.of("from", original.currency(), "to", target));
        }

        long convertedMinor = convertMinor(original, target, rate.value());
        return new FxSnapshot(original, rate, Money.of(convertedMinor, target));
    }

    private static long convertMinor(Money original, String target, BigDecimal rate) {
        int exponentShift = CurrencyMinorUnits.exponentOf(target) - CurrencyMinorUnits.exponentOf(original.currency());
        BigDecimal exact = BigDecimal.valueOf(original.amountMinor())
                .multiply(rate)
                .scaleByPowerOfTen(exponentShift);
        BigDecimal rounded = exact.setScale(0, RoundingMode.HALF_EVEN);
        if (rounded.signum() == 0) {
            throw new DomainException(ErrorCode.AMOUNT_TOO_SMALL,
                    "This amount is worth less than the smallest unit of " + target + " at that rate.",
                    Map.of("currency", target));
        }
        try {
            return rounded.longValueExact();
        } catch (ArithmeticException tooLarge) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "The converted amount is too large.",
                    Map.of("currency", target));
        }
    }
}
