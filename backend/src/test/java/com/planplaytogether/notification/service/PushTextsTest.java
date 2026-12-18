package com.planplaytogether.notification.service;

import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.money.Money;
import org.junit.jupiter.api.Test;

class PushTextsTest {

    @Test
    void moneyFollowsTheCurrencyExponent() {
        assertThat(PushTexts.money(Money.of(1855, "EUR"))).isEqualTo("EUR 18.55");
        assertThat(PushTexts.money(Money.of(3000, "JPY"))).isEqualTo("JPY 3000");
        assertThat(PushTexts.money(Money.of(1234, "KWD"))).isEqualTo("KWD 1.234");
    }

    @Test
    void aLongTextIsCutWithoutSplittingAnEmoji() {
        String text = "a".repeat(PushTexts.PREVIEW_MAX - 1) + "😀😀";
        String preview = PushTexts.preview(text);

        assertThat(preview).endsWith("😀…");
        assertThat(preview.codePointCount(0, preview.length())).isEqualTo(PushTexts.PREVIEW_MAX + 1);
        assertThat(PushTexts.preview("  short\n\ttext ")).isEqualTo("short text");
    }
}
