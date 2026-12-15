package com.planplaytogether.expense.domain;

import java.util.Comparator;
import java.util.UUID;

/**
 * The single "ordered by user id" used for remainder cents and stable output order (contract §8):
 * lexicographic order of the canonical lower-case UUID string, i.e. unsigned byte order. This equals PostgreSQL's
 * uuid ordering and is trivial to reproduce on iOS ({@code uuidString.lowercased()}).
 *
 * <p>Deliberately NOT {@link UUID#compareTo}: it compares signed longs, so ids starting with 8–f would sort before
 * 0–7 and the backend would disagree with every other client.
 */
public final class UserIdOrder {

    /** Unsigned comparison of the two halves — same order as comparing the fixed-width lower-case hex strings. */
    public static final Comparator<UUID> CANONICAL = (a, b) -> {
        int high = Long.compareUnsigned(a.getMostSignificantBits(), b.getMostSignificantBits());
        return high != 0 ? high : Long.compareUnsigned(a.getLeastSignificantBits(), b.getLeastSignificantBits());
    };

    private UserIdOrder() {
    }
}
