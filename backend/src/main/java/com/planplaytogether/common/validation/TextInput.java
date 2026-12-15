package com.planplaytogether.common.validation;

import com.planplaytogether.common.error.DomainException;

/**
 * Rules for user-entered text that other people see (names, titles, notes): trimmed; length counted in Unicode code
 * points like PostgreSQL {@code VARCHAR(n)}; control, format (zero-width, bidi overrides such as U+202E),
 * line/paragraph separators (U+2028/9), private-use, surrogate and unassigned code points refused — PostgreSQL rejects NUL, and the others allow impersonation.
 * Violations are {@code 400 VALIDATION_FAILED} on the given field.
 */
public final class TextInput {

    private TextInput() {
    }

    /** A required single-line value: trimmed, 1..max code points. */
    public static String requiredLine(String raw, String field, int maxCodePoints) {
        String text = raw == null ? "" : raw.strip();
        if (text.isEmpty() || codePoints(text) > maxCodePoints) {
            throw DomainException.invalidField(field, "must be 1–" + maxCodePoints + " characters");
        }
        rejectForbidden(text, field, false);
        return text;
    }

    /** An optional value: trimmed, {@code null} when null or blank, else at most max code points. */
    public static String optional(String raw, String field, int maxCodePoints, boolean allowNewlines) {
        String text = raw == null ? null : raw.strip();
        if (text == null || text.isEmpty()) {
            return null;
        }
        if (codePoints(text) > maxCodePoints) {
            throw DomainException.invalidField(field, "must be at most " + maxCodePoints + " characters");
        }
        rejectForbidden(text, field, allowNewlines);
        return text;
    }

    private static void rejectForbidden(String text, String field, boolean allowNewlines) {
        boolean forbidden = text.codePoints().anyMatch(cp -> {
            if (allowNewlines && cp == '\n') {
                return false;
            }
            int type = Character.getType(cp);
            return type == Character.CONTROL || type == Character.FORMAT
                    || type == Character.SURROGATE || type == Character.UNASSIGNED
                    || type == Character.LINE_SEPARATOR || type == Character.PARAGRAPH_SEPARATOR
                    || type == Character.PRIVATE_USE;
        });
        if (forbidden) {
            throw DomainException.invalidField(field, "contains invalid characters");
        }
    }

    private static int codePoints(String text) {
        return text.codePointCount(0, text.length());
    }
}
