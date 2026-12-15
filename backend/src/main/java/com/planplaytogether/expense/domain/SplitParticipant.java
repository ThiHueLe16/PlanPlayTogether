package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/**
 * One person who shares an expense, as requested. Only people listed here get a split row; everyone else in the
 * plan owes nothing for this expense.
 *
 * @param amountMinor required for {@link SplitType#EXACT} (plan-currency minor units), otherwise null
 * @param shares      required for {@link SplitType#SHARES} (weight &gt; 0), otherwise null
 */
public record SplitParticipant(UUID userId, Long amountMinor, Integer shares) {

    public SplitParticipant {
        Objects.requireNonNull(userId, "userId");
    }

    public static SplitParticipant equal(UUID userId) {
        return new SplitParticipant(userId, null, null);
    }

    public static SplitParticipant exact(UUID userId, long amountMinor) {
        return new SplitParticipant(userId, amountMinor, null);
    }

    public static SplitParticipant weighted(UUID userId, int shares) {
        return new SplitParticipant(userId, null, shares);
    }
}
