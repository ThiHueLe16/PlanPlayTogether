package com.planplaytogether.common.validation;

import com.planplaytogether.common.error.DomainException;

/**
 * Rules for user-entered text that other people see (names, titles, notes): trimmed; length counted in Unicode code
 * points like PostgreSQL {@code VARCHAR(n)}; control, format (zero-width, bidi overrides such as U+202E),
 * line/paragraph separators (U+2028/9), private-use, surrogate and unassigned code points refused — PostgreSQL rejects NUL, and the others allow impersonation.
 * Violations are {@code 400 VALIDATION_FAILED} on the given field.
 */
public final class TextInput {

    private static final int ZWJ = 0x200D;
    private static final int ZWNJ = 0x200C;
    private static final int BLACK_FLAG = 0x1F3F4;
    private static final int CANCEL_TAG = 0xE007F;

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
        int[] cps = text.codePoints().toArray();
        for (int i = 0; i < cps.length; i++) {
            int cp = cps[i];
            if (allowNewlines && cp == '\n') {
                continue;
            }
            if (cp == BLACK_FLAG && i + 1 < cps.length && isTag(cps[i + 1])) {
                i = endOfTagSequence(cps, i + 1, field);   // e.g. 🏴 + tags "gbeng" + CANCEL TAG = England's flag
                continue;
            }
            if (cp == ZWJ || cp == ZWNJ) {
                // Only between two visible characters (👨‍👩‍👧, Persian words); never leading, trailing or doubled.
                if (i == 0 || i == cps.length - 1 || isJoiner(cps[i - 1]) || isJoiner(cps[i + 1])
                        || isInvisible(cps[i - 1]) || isInvisible(cps[i + 1])) {
                    throw invalidCharacters(field);
                }
                continue;
            }
            if (isInvisible(cp)) {
                throw invalidCharacters(field);
            }
        }
    }

    /** Index of the CANCEL TAG that ends a flag tag sequence starting at {@code first}; anything else is invalid. */
    private static int endOfTagSequence(int[] cps, int first, String field) {
        for (int i = first; i < cps.length; i++) {
            if (cps[i] == CANCEL_TAG) {
                return i;
            }
            if (!isTag(cps[i])) {
                break;
            }
        }
        throw invalidCharacters(field);
    }

    private static boolean isTag(int cp) {
        return cp >= 0xE0020 && cp <= 0xE007E;
    }

    private static boolean isJoiner(int cp) {
        return cp == ZWJ || cp == ZWNJ;
    }

    /** Control/format/unassigned/private-use code points (incl. ZWJ, tags, bidi overrides) and line separators. */
    private static boolean isInvisible(int cp) {
        int type = Character.getType(cp);
        return type == Character.CONTROL || type == Character.FORMAT
                || type == Character.SURROGATE || type == Character.UNASSIGNED
                || type == Character.LINE_SEPARATOR || type == Character.PARAGRAPH_SEPARATOR
                || type == Character.PRIVATE_USE;
    }

    private static DomainException invalidCharacters(String field) {
        return DomainException.invalidField(field, "contains invalid characters");
    }

    private static int codePoints(String text) {
        return text.codePointCount(0, text.length());
    }
}
