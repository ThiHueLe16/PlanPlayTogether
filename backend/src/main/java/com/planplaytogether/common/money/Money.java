package com.planplaytogether.common.money;


/**
 * An amount in integer minor units of one ISO-4217 currency (1450 EUR = €14.50, 3000 JPY = ¥3,000).
 * May be negative (signed balances). Arithmetic is overflow-checked and refuses to mix currencies
 * ({@link IllegalArgumentException}). An unsupported currency code fails with {@code VALIDATION_FAILED}.
 */
public record Money(long amountMinor, String currency) {

    public Money {
        currency = CurrencyMinorUnits.requireValid(currency);
    }

    public static Money of(long amountMinor, String currency) {
        return new Money(amountMinor, currency);
    }

    public static Money zero(String currency) {
        return new Money(0, currency);
    }

    public Money plus(Money other) {
        requireSameCurrency(other);
        return new Money(Math.addExact(amountMinor, other.amountMinor), currency);
    }

    public Money minus(Money other) {
        requireSameCurrency(other);
        return new Money(Math.subtractExact(amountMinor, other.amountMinor), currency);
    }

    public Money negate() {
        return new Money(Math.negateExact(amountMinor), currency);
    }

    public boolean isPositive() {
        return amountMinor > 0;
    }

    public boolean isNegative() {
        return amountMinor < 0;
    }

    public boolean isZero() {
        return amountMinor == 0;
    }

    /** Mixing currencies in arithmetic is a programming error (user input is validated before), hence not a 422. */
    private void requireSameCurrency(Money other) {
        if (!currency.equals(other.currency)) {
            throw new IllegalArgumentException("Cannot combine " + currency + " and " + other.currency + " amounts");
        }
    }
}
