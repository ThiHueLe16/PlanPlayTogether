package com.planplaytogether.expense.domain;

import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.TreeSet;
import java.util.UUID;

/**
 * Turns a plan's per-person sums and its strict pairwise balances into "who paid what" (pure; no Spring, no DB).
 * The total is what was paid for the plan's non-deleted expenses; it does not include settlements, which only move
 * money back between people. Nothing here re-computes a balance: {@code stillToPay} / {@code toGetBack} are read
 * from {@link PairwiseBalances}.
 */
public final class SpendingCalculator {

    /**
     * @param totals   per-person sums (people with none may be absent)
     * @param pairwise the plan's balances
     * @param members  people to list even at 0 (the plan's active members)
     * @return everyone in {@code members}, {@code totals} or an open pair, ordered by {@link UserIdOrder#CANONICAL}
     */
    public PlanSpending calculate(List<PersonTotals> totals, PairwiseBalances pairwise, Collection<UUID> members) {
        Objects.requireNonNull(totals, "totals");
        Objects.requireNonNull(pairwise, "pairwise");
        Objects.requireNonNull(members, "members");
        Map<UUID, PersonTotals> byUser = new HashMap<>();
        for (PersonTotals row : totals) {
            if (byUser.put(row.userId(), row) != null) {
                throw new IllegalArgumentException("One row per person: " + row.userId());
            }
        }
        TreeSet<UUID> people = new TreeSet<>(UserIdOrder.CANONICAL);
        people.addAll(members);
        people.addAll(byUser.keySet());
        pairwise.pairs().forEach(pair -> {
            people.add(pair.debtor());
            people.add(pair.creditor());
        });

        long total = 0;
        List<PersonSpending> result = new ArrayList<>(people.size());
        for (UUID person : people) {
            PersonTotals sums = byUser.getOrDefault(person, PersonTotals.none(person));
            total = Math.addExact(total, sums.paidMinor());
            result.add(personSpending(sums, pairwise.openPairsOf(person)));
        }
        return new PlanSpending(total, result);
    }

    private static PersonSpending personSpending(PersonTotals sums, List<PairBalance> open) {
        UUID person = sums.userId();
        List<PairBalance> owes = open.stream().filter(pair -> pair.debtor().equals(person)).toList();
        List<PairBalance> owedBy = open.stream().filter(pair -> pair.creditor().equals(person)).toList();
        long stillToPay = owes.stream().mapToLong(PairBalance::amountMinor).reduce(0L, Math::addExact);
        long toGetBack = owedBy.stream().mapToLong(PairBalance::amountMinor).reduce(0L, Math::addExact);
        long paidSoFar = Math.subtractExact(Math.addExact(sums.paidMinor(), sums.sentMinor()), sums.receivedMinor());
        return new PersonSpending(person, sums.shareMinor(), sums.paidMinor(), sums.sentMinor(), sums.receivedMinor(),
                paidSoFar, stillToPay, toGetBack, owes, owedBy);
    }
}
