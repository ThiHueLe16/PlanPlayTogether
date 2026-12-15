package com.planplaytogether.common.money;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.planplaytogether.common.error.ErrorCode;
import org.junit.jupiter.api.Test;

class MoneyTest {

    @Test
    void addsAndSubtractsInTheSameCurrency() {
        Money a = Money.of(1450, "EUR");
        Money b = Money.of(550, "EUR");

        assertThat(a.plus(b)).isEqualTo(Money.of(2000, "EUR"));
        assertThat(b.minus(a)).isEqualTo(Money.of(-900, "EUR"));
        assertThat(b.minus(a).isNegative()).isTrue();
        assertThat(a.negate()).isEqualTo(Money.of(-1450, "EUR"));
        assertThat(Money.zero("JPY").isZero()).isTrue();
    }

    @Test
    void mixingCurrenciesIsAProgrammingError() {
        assertThatThrownBy(() -> Money.of(100, "EUR").plus(Money.of(100, "USD")))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void rejectsInvalidCurrency() {
        assertDomainError(() -> Money.of(100, "eur"), ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void overflowFailsInsteadOfWrapping() {
        assertThatThrownBy(() -> Money.of(Long.MAX_VALUE, "EUR").plus(Money.of(1, "EUR")))
                .isInstanceOf(ArithmeticException.class);
    }
}
