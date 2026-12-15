package com.planplaytogether.expense.domain;

import java.util.Objects;
import java.util.UUID;

/**
 * My pairwise balance with one other member, from my point of view: {@code netMinor > 0} they owe me (green),
 * {@code < 0} I owe them (red), {@code 0} settled (grey).
 */
public record MemberNet(UUID userId, long netMinor) {

    public MemberNet {
        Objects.requireNonNull(userId, "userId");
    }
}
