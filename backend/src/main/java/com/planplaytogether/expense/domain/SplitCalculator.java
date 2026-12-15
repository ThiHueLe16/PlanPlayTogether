package com.planplaytogether.expense.domain;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.math.BigInteger;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;

/**
 * Divides an expense total (plan-currency minor units, i.e. AFTER FX conversion) among the selected participants.
 * Pure and deterministic: the result never depends on input order, and the shares always add up to the total.
 *
 * <ul>
 *   <li>EQUAL — {@code total / n} each; the {@code total % n} leftover units go one each to the first participants
 *       in {@link UserIdOrder}. €10.00 / 3 → 334, 333, 333.</li>
 *   <li>EXACT — given amounts (≥ 0) must add up to the total, else {@code SPLIT_SUM_MISMATCH}.</li>
 *   <li>SHARES — {@code floor(total × w / Σw)} each, then the leftover units one each by largest remainder,
 *       ties in {@link UserIdOrder}.</li>
 * </ul>
 * People not in {@code participants} get no row and therefore owe nothing for this expense.
 * The result is ordered by {@link UserIdOrder}.
 */
public final class SplitCalculator {

    private static final Comparator<SplitParticipant> BY_USER = Comparator.comparing(SplitParticipant::userId,
            UserIdOrder.CANONICAL);

    public List<SplitShare> split(long totalMinor, SplitType type, List<SplitParticipant> participants) {
        if (totalMinor <= 0) {
            throw invalid("The expense total must be greater than 0.", Map.of("totalMinor", totalMinor));
        }
        if (type == null) {
            throw invalid("Choose how to split the expense.", Map.of());
        }
        List<SplitParticipant> ordered = validatedAndOrdered(type, participants);
        return switch (type) {
            case EQUAL -> splitEqually(totalMinor, ordered);
            case EXACT -> splitExactly(totalMinor, ordered);
            case SHARES -> splitByShares(totalMinor, ordered);
        };
    }

    private static List<SplitShare> splitEqually(long total, List<SplitParticipant> ordered) {
        int n = ordered.size();
        long base = total / n;
        long leftover = total % n;
        List<SplitShare> result = new ArrayList<>(n);
        for (int i = 0; i < n; i++) {
            long share = base + (i < leftover ? 1 : 0);
            result.add(new SplitShare(ordered.get(i).userId(), share, null));
        }
        return List.copyOf(result);
    }

    private static List<SplitShare> splitExactly(long total, List<SplitParticipant> ordered) {
        long sum = 0;
        boolean overflow = false;
        for (SplitParticipant p : ordered) {
            try {
                sum = Math.addExact(sum, p.amountMinor());
            } catch (ArithmeticException e) {
                overflow = true;
                break;
            }
        }
        if (overflow || sum != total) {
            throw new DomainException(ErrorCode.SPLIT_SUM_MISMATCH,
                    "The exact amounts must add up to the expense total.",
                    overflow ? Map.of("expectedMinor", total) : Map.of("expectedMinor", total, "actualMinor", sum));
        }
        return ordered.stream()
                .map(p -> new SplitShare(p.userId(), p.amountMinor(), null))
                .toList();
    }

    private static List<SplitShare> splitByShares(long total, List<SplitParticipant> ordered) {
        BigInteger totalWeight = ordered.stream()
                .map(p -> BigInteger.valueOf(p.shares()))
                .reduce(BigInteger.ZERO, BigInteger::add);
        BigInteger bigTotal = BigInteger.valueOf(total);

        int n = ordered.size();
        long[] shares = new long[n];
        BigInteger[] remainders = new BigInteger[n];
        long assigned = 0;
        for (int i = 0; i < n; i++) {
            BigInteger[] quotientAndRemainder = bigTotal.multiply(BigInteger.valueOf(ordered.get(i).shares()))
                    .divideAndRemainder(totalWeight);
            shares[i] = quotientAndRemainder[0].longValueExact();   // ≤ total, always fits
            remainders[i] = quotientAndRemainder[1];
            assigned += shares[i];
        }

        // Leftover < n. Hand out one unit each.
        long leftover = total - assigned;
        List<Integer> byRemainder = new ArrayList<>(n);
        for (int i = 0; i < n; i++) {
            byRemainder.add(i);
        }
        // Largest remainder first; ties by position, and positions are already in user-id order.
        byRemainder.sort(Comparator.comparing((Integer i) -> remainders[i]).reversed()
                .thenComparingInt(i -> i));
        for (int k = 0; k < leftover; k++) {
            shares[byRemainder.get(k)]++;
        }

        List<SplitShare> result = new ArrayList<>(n);
        for (int i = 0; i < n; i++) {
            result.add(new SplitShare(ordered.get(i).userId(), shares[i], ordered.get(i).shares()));
        }
        return List.copyOf(result);
    }

    private static List<SplitParticipant> validatedAndOrdered(SplitType type, List<SplitParticipant> participants) {
        if (participants == null || participants.isEmpty()) {
            throw new DomainException(ErrorCode.NO_PARTICIPANTS, "Pick at least one person to split with.");
        }
        Set<UUID> seen = new HashSet<>();
        for (SplitParticipant p : participants) {
            Objects.requireNonNull(p, "participant");
            if (!seen.add(p.userId())) {
                throw invalid("Each person can appear only once in a split.", Map.of("userId", p.userId().toString()));
            }
            validateFields(type, p);
        }
        return participants.stream().sorted(BY_USER).toList();
    }

    private static void validateFields(SplitType type, SplitParticipant p) {
        Map<String, Object> who = Map.of("userId", p.userId().toString());
        switch (type) {
            case EQUAL -> {
                if (p.amountMinor() != null || p.shares() != null) {
                    throw invalid("An equal split takes no amounts or shares.", who);
                }
            }
            case EXACT -> {
                if (p.amountMinor() == null || p.shares() != null) {
                    throw invalid("An exact split needs an amount for every participant.", who);
                }
                if (p.amountMinor() < 0) {
                    throw invalid("Amounts cannot be negative.", who);
                }
            }
            case SHARES -> {
                if (p.shares() == null || p.amountMinor() != null) {
                    throw invalid("A split by shares needs a share count for every participant.", who);
                }
                if (p.shares() <= 0) {
                    throw invalid("Share counts must be at least 1.", who);
                }
            }
        }
    }

    private static DomainException invalid(String message, Map<String, Object> details) {
        return new DomainException(ErrorCode.VALIDATION_FAILED, message, details);
    }
}
