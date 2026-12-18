package com.planplaytogether.notification.service;

import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.math.BigDecimal;
import java.util.Map;
import java.util.UUID;

/** The English texts of notifications: exact money, short previews. */
final class PushTexts {

    /** Longest text preview, in code points (a lock-screen line or two). */
    static final int PREVIEW_MAX = 180;

    private PushTexts() {
    }

    /** {@code EUR 18.55}, {@code JPY 3000}: from minor units and the currency's exponent, never a double. */
    static String money(Money money) {
        int exponent = CurrencyMinorUnits.exponentOf(money.currency());
        return money.currency() + " " + BigDecimal.valueOf(money.amountMinor(), exponent).toPlainString();
    }

    static String name(Map<UUID, UserSummary> people, UUID userId) {
        UserSummary person = people.get(userId);
        if (person == null) {
            return "Someone";
        }
        if (person.displayName() != null) {
            return person.displayName();
        }
        return person.handle() != null ? "@" + person.handle() : "Someone";
    }

    /** The text cut to {@link #PREVIEW_MAX} code points (never inside a surrogate pair), with "…" when cut. */
    static String preview(String text) {
        String flat = text.strip().replaceAll("\\s+", " ");
        if (flat.codePointCount(0, flat.length()) <= PREVIEW_MAX) {
            return flat;
        }
        return flat.substring(0, flat.offsetByCodePoints(0, PREVIEW_MAX)).stripTrailing() + "…";
    }
}
