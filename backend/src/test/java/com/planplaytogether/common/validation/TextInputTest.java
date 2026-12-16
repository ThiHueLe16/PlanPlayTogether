package com.planplaytogether.common.validation;

import static com.planplaytogether.common.error.DomainAssertions.assertFieldError;
import static org.assertj.core.api.Assertions.assertThat;

import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class TextInputTest {

    @Test
    void emojiSequencesAndJoinersAreAllowedButOtherFormatCharactersAreNot() {
        String family = "\uD83D\uDC68\u200D\uD83D\uDC69\u200D\uD83D\uDC67";   // 👨‍👩‍👧 (ZWJ sequence)
        String england = "\uD83C\uDFF4\uDB40\uDC67\uDB40\uDC62\uDB40\uDC65\uDB40\uDC6E\uDB40\uDC67\uDB40\uDC7F";
        String persian = "\u0645\u06CC\u200C\u062E\u0648\u0627\u0647\u0645";   // needs ZWNJ
        assertThat(TextInput.requiredLine(family, "title", 10)).isEqualTo(family);
        assertThat(TextInput.requiredLine(england, "title", 10)).isEqualTo(england);
        assertThat(TextInput.requiredLine(persian, "title", 10)).isEqualTo(persian);
        assertFieldError(() -> TextInput.requiredLine("a\u202Eb", "title", 10), "title");   // RTL override
        assertFieldError(() -> TextInput.requiredLine("a\u200Bb", "title", 10), "title");   // zero-width space
    }

    @Test
    void joinersAndTagsCannotHideTextOrPadNames() {
        assertFieldError(() -> TextInput.requiredLine("Anna\uDB40\uDC41", "name", 10), "name");   // lone tag
        assertFieldError(() -> TextInput.requiredLine("\uD83C\uDFF4\uDB40\uDC67\uDB40\uDC62", "name", 10), "name");   // no CANCEL TAG
        assertFieldError(() -> TextInput.requiredLine("Anna\u200D", "name", 10), "name");   // trailing ZWJ
        assertFieldError(() -> TextInput.requiredLine("\u200DAnna", "name", 10), "name");   // leading ZWJ
        assertFieldError(() -> TextInput.requiredLine("An\u200D\u200Dna", "name", 10), "name");   // doubled
        assertFieldError(() -> TextInput.requiredLine("An\u200D\u202Ena", "name", 10), "name");   // next to an override
    }

    @Test
    void requiredLineIsTrimmed() {
        assertThat(TextInput.requiredLine("  Munich trip \t", "title", 100)).isEqualTo("Munich trip");
    }

    @Test
    void requiredLineRefusesNullBlankAndTooLong() {
        assertFieldError(() -> TextInput.requiredLine(null, "title", 5), "title");
        assertFieldError(() -> TextInput.requiredLine("   ", "title", 5), "title");
        assertFieldError(() -> TextInput.requiredLine("abcdef", "title", 5), "title");
    }

    @Test
    void lengthCountsCodePointsNotUtf16Units() {
        String fourEmoji = "😀😀😀😀";   // 8 UTF-16 units, 4 code points
        assertThat(TextInput.requiredLine(fourEmoji, "title", 4)).isEqualTo(fourEmoji);
        assertFieldError(() -> TextInput.requiredLine(fourEmoji, "title", 3), "title");
    }

    @Test
    void optionalTurnsNullAndBlankIntoNull() {
        assertThat(TextInput.optional(null, "bio", 10, true)).isNull();
        assertThat(TextInput.optional(" \n ", "bio", 10, true)).isNull();
        assertThat(TextInput.optional(" hi ", "bio", 10, true)).isEqualTo("hi");
        assertFieldError(() -> TextInput.optional("12345678901", "bio", 10, true), "bio");
    }

    @Test
    void newlinesOnlyWhereAllowed() {
        assertThat(TextInput.optional("line 1\nline 2", "bio", 100, true)).isEqualTo("line 1\nline 2");
        assertFieldError(() -> TextInput.optional("line 1\nline 2", "destination", 100, false), "destination");
        assertFieldError(() -> TextInput.requiredLine("line 1\nline 2", "title", 100), "title");
        assertFieldError(() -> TextInput.optional("a\r\nb", "bio", 100, true), "bio");
    }

    @ParameterizedTest
    @ValueSource(strings = {"a\u0000b", "a\u0007b", "a​b", "a‮b", "a b", "a b", "ab",
            "a͸b"})
    void refusesInvisibleAndUnsafeCharacters(String value) {
        assertFieldError(() -> TextInput.optional(value, "bio", 100, true), "bio");
        assertFieldError(() -> TextInput.requiredLine(value, "title", 100), "title");
    }

    @Test
    void acceptsOrdinaryInternationalText() {
        assertThat(TextInput.requiredLine("Đà Lạt — 東京 · Zürich 🇩🇪", "title", 100)).isNotBlank();
    }

}
