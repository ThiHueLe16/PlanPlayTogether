package com.planplaytogether.expense.domain;

import java.util.List;
import java.util.Objects;
import java.util.UUID;

/**
 * The Money tab for one user: overall net at the top, then every other member with the exact pairwise balance.
 * {@code netMinor = totalOwedToMeMinor − totalIOweMinor}; totals are sums of pairwise amounts (no re-routing).
 */
public record MemberBalanceView(UUID me, long netMinor, long totalOwedToMeMinor, long totalIOweMinor,
                                List<MemberNet> members) {

    public MemberBalanceView {
        Objects.requireNonNull(me, "me");
        members = List.copyOf(members);
    }
}
