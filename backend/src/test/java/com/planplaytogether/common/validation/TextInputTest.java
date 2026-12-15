package com.planplaytogether.common.validation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class TextInputTest {

    @Test
    void requiredLineIsTrimmed() {
        assertThat(TextInput.requiredLine("  Munich trip \t", "title", 100)).isEqualTo("Munich trip");
    }

    @Test
    void requiredLineRefusesNullBlankAndTooLong() {
        expectFieldError(() -> TextInput.requiredLine(null, "title", 5), "title");
        expectFieldError(() -> TextInput.requiredLine("   ", "title", 5), "title");
        expectFieldError(() -> TextInput.requiredLine("abcdef", "title", 5), "title");
    }

    @Test
    void lengthCountsCodePointsNotUtf16Units() {
        String fourEmoji = "😀😀😀😀";   // 8 UTF-16 units, 4 code points
        assertThat(TextInput.requiredLine(fourEmoji, "title", 4)).isEqualTo(fourEmoji);
        expectFieldError(() -> TextInput.requiredLine(fourEmoji, "title", 3), "title");
    }

    @Test
    void optionalTurnsNullAndBlankIntoNull() {
        assertThat(TextInput.optional(null, "bio", 10, true)).isNull();
        assertThat(TextInput.optional(" \n ", "bio", 10, true)).isNull();
        assertThat(TextInput.optional(" hi ", "bio", 10, true)).isEqualTo("hi");
        expectFieldError(() -> TextInput.optional("12345678901", "bio", 10, true), "bio");
    }

    @Test
    void newlinesOnlyWhereAllowed() {
        assertThat(TextInput.optional("line 1\nline 2", "bio", 100, true)).isEqualTo("line 1\nline 2");
        expectFieldError(() -> TextInput.optional("line 1\nline 2", "destination", 100, false), "destination");
        expectFieldError(() -> TextInput.requiredLine("line 1\nline 2", "title", 100), "title");
        expectFieldError(() -> TextInput.optional("a\r\nb", "bio", 100, true), "bio");
    }

    @ParameterizedTest
    @ValueSource(strings = {"a\u0000b", "a\u0007b", "a​b", "a‮b", "a b", "a b", "ab",
            "a͸b"})
    void refusesInvisibleAndUnsafeCharacters(String value) {
        expectFieldError(() -> TextInput.optional(value, "bio", 100, true), "bio");
        expectFieldError(() -> TextInput.requiredLine(value, "title", 100), "title");
    }

    @Test
    void acceptsOrdinaryInternationalText() {
        assertThat(TextInput.requiredLine("Đà Lạt — 東京 · Zürich 🇩🇪", "title", 100)).isNotBlank();
    }

    private static void expectFieldError(Runnable call, String field) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(DomainException.class, ex -> {
                    assertThat(ex.code()).isEqualTo(ErrorCode.VALIDATION_FAILED);
                    @SuppressWarnings("unchecked")
                    List<FieldErrorDetail> errors = (List<FieldErrorDetail>) ex.details().get("fieldErrors");
                    assertThat(errors).extracting(FieldErrorDetail::field).containsExactly(field);
                });
    }
}
