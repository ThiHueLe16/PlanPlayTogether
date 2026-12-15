package com.planplaytogether.common.money;

import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.math.BigDecimal;
import org.junit.jupiter.api.Test;

/** The snapshot enforces the same invariants as the schema's expenses_fx_consistent / amount checks. */
class FxSnapshotTest {

    private static final FxRate MANUAL = FxRate.manual(new BigDecimal("0.0062"), null);

    @Test
    void validSnapshotsAreAccepted() {
        assertThatCode(() -> new FxSnapshot(Money.of(4500, "EUR"), FxRate.identity(), Money.of(4500, "EUR")))
                .doesNotThrowAnyException();
        assertThatCode(() -> new FxSnapshot(Money.of(3000, "JPY"), MANUAL, Money.of(1860, "EUR")))
                .doesNotThrowAnyException();
    }

    @Test
    void identityRateOnAConversionIsRejected() {
        assertThatThrownBy(() -> new FxSnapshot(Money.of(3000, "JPY"), FxRate.identity(), Money.of(1860, "EUR")))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void realRateWithoutConversionIsRejected() {
        assertThatThrownBy(() -> new FxSnapshot(Money.of(4500, "EUR"), MANUAL, Money.of(4500, "EUR")))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void sameCurrencyMustKeepTheAmount() {
        assertThatThrownBy(() -> new FxSnapshot(Money.of(4500, "EUR"), FxRate.identity(), Money.of(4400, "EUR")))
                .isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void amountsMustBePositive() {
        assertThatThrownBy(() -> new FxSnapshot(Money.of(3000, "JPY"), MANUAL, Money.of(0, "EUR")))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new FxSnapshot(Money.of(-1, "EUR"), FxRate.identity(), Money.of(-1, "EUR")))
                .isInstanceOf(IllegalArgumentException.class);
    }
}
