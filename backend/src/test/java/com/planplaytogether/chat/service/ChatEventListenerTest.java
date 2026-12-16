package com.planplaytogether.chat.service;

import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.money.Money;
import org.junit.jupiter.api.Test;

class ChatEventListenerTest {

    @Test
    void amountsAreFormattedExactlyWithTheCurrencyExponent() {
        assertThat(ChatEventListener.format(Money.of(1855, "EUR"))).isEqualTo("EUR 18.55");
        assertThat(ChatEventListener.format(Money.of(5, "EUR"))).isEqualTo("EUR 0.05");
        assertThat(ChatEventListener.format(Money.of(3000, "JPY"))).isEqualTo("JPY 3000");
        assertThat(ChatEventListener.format(Money.of(12345, "KWD"))).isEqualTo("KWD 12.345");
        assertThat(ChatEventListener.format(Money.of(-250, "EUR"))).isEqualTo("EUR -2.50");
    }
}
