package com.planplaytogether.expense.domain;

import java.util.ArrayList;
import java.util.Comparator;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;

/**
 * Immutable result of {@link PairwiseBalanceCalculator}: one signed net amount per pair of people who ever shared an
 * expense or a settlement. Strictly pairwise — what A owes B is never moved onto C.
 */
public final class PairwiseBalances {

    private static final Comparator<PairBalance> PAIR_ORDER = Comparator
            .comparing(PairBalance::debtor, UserIdOrder.CANONICAL)
            .thenComparing(PairBalance::creditor, UserIdOrder.CANONICAL);

    /** Key with {@code low < high} in {@link UserIdOrder}; the value is what {@code low} owes {@code high} (signed). */
    record UnorderedPair(UUID low, UUID high) {

        static UnorderedPair of(UUID a, UUID b) {
            return UserIdOrder.CANONICAL.compare(a, b) < 0 ? new UnorderedPair(a, b) : new UnorderedPair(b, a);
        }
    }

    private final Map<UnorderedPair, Long> lowOwesHigh;
    private final List<PairBalance> pairs;

    PairwiseBalances(Map<UnorderedPair, Long> lowOwesHigh) {
        this.lowOwesHigh = Map.copyOf(lowOwesHigh);
        List<PairBalance> nonZero = new ArrayList<>();
        this.lowOwesHigh.forEach((pair, amount) -> {
            if (amount > 0) {
                nonZero.add(new PairBalance(pair.low(), pair.high(), amount));
            } else if (amount < 0) {
                nonZero.add(new PairBalance(pair.high(), pair.low(), Math.negateExact(amount)));
            }
        });
        nonZero.sort(PAIR_ORDER);
        this.pairs = List.copyOf(nonZero);
    }

    /** Every non-zero pair (the contract's {@code groupPairs}), ordered by debtor then creditor. */
    public List<PairBalance> pairs() {
        return pairs;
    }

    /** My balance with {@code other}: positive = they owe me, negative = I owe them, 0 = settled / never shared. */
    public long netBetween(UUID me, UUID other) {
        Objects.requireNonNull(me, "me");
        Objects.requireNonNull(other, "other");
        if (me.equals(other)) {
            return 0;
        }
        UnorderedPair pair = UnorderedPair.of(me, other);
        long lowOwes = lowOwesHigh.getOrDefault(pair, 0L);
        return pair.high().equals(me) ? lowOwes : Math.negateExact(lowOwes);
    }

    /** How much {@code debtor} currently owes {@code creditor} (0 if nothing, or if it is the other way round). */
    public long debtOf(UUID debtor, UUID creditor) {
        return Math.max(0, netBetween(creditor, debtor));
    }

    /** True if {@code user} owes or is owed anything by anyone — leaving the plan is blocked while true. */
    public boolean hasOpenBalance(UUID user) {
        return !openPairsOf(user).isEmpty();
    }

    /** The non-zero pairs involving {@code user} (for the {@code MEMBER_HAS_OPEN_BALANCE} details). */
    public List<PairBalance> openPairsOf(UUID user) {
        Objects.requireNonNull(user, "user");
        return pairs.stream().filter(p -> p.debtor().equals(user) || p.creditor().equals(user)).toList();
    }

    /**
     * The Money-tab view for {@code me}. {@code otherMembers} are listed in the given order (duplicates and
     * {@code me} skipped) and always appear, even at 0. Totals cover every pair involving {@code me} — including
     * people not in {@code otherMembers}. Phase 3 passes the ACTIVE members; that is complete only because a former
     * member's balance is always 0 (leaving requires it, and new expenses may only involve ACTIVE members).
     */
    public MemberBalanceView viewFor(UUID me, List<UUID> otherMembers) {
        Objects.requireNonNull(me, "me");
        Objects.requireNonNull(otherMembers, "otherMembers");
        long owedToMe = 0;
        long iOwe = 0;
        for (PairBalance pair : openPairsOf(me)) {
            if (pair.creditor().equals(me)) {
                owedToMe = Math.addExact(owedToMe, pair.amountMinor());
            } else {
                iOwe = Math.addExact(iOwe, pair.amountMinor());
            }
        }
        List<MemberNet> members = new ArrayList<>();
        for (UUID other : new LinkedHashSet<>(otherMembers)) {
            if (!other.equals(me)) {
                members.add(new MemberNet(other, netBetween(me, other)));
            }
        }
        return new MemberBalanceView(me, Math.subtractExact(owedToMe, iOwe), owedToMe, iOwe, members);
    }
}
