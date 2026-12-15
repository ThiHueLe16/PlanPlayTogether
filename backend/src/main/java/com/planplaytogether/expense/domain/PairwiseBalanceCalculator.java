package com.planplaytogether.expense.domain;

import java.util.Collection;
import java.util.HashMap;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;

/**
 * Nets the plan's debts per pair of people — strict pairwise, no re-routing through third parties.
 *
 * <p>Inputs come from two SQL aggregates (never from loading expenses): per (debtor, payer) the sum of the
 * debtor's split shares on non-deleted expenses where debtor ≠ payer, and per (from, to) the sum of CONFIRMED
 * settlements. For each unordered pair {A, B}: {@code A owes B = debt(A→B) − debt(B→A) − paid(A→B) + paid(B→A)}.
 *
 * <p>Example (contract §8): A paid €30 for A, B, C; B paid €12 for A, B → B owes A €10, A owes B €6 → net B owes
 * A €4; C owes A €10 and is never routed through B. A member who took part in nothing has 0 with everyone.
 */
public final class PairwiseBalanceCalculator {

    public PairwiseBalances calculate(Collection<DebtEdge> debts, Collection<ConfirmedPayment> payments) {
        Objects.requireNonNull(debts, "debts");
        Objects.requireNonNull(payments, "payments");
        Map<PairwiseBalances.UnorderedPair, Long> lowOwesHigh = new HashMap<>();
        for (DebtEdge debt : debts) {
            add(lowOwesHigh, debt.debtor(), debt.creditor(), debt.amountMinor());
        }
        for (ConfirmedPayment payment : payments) {
            // Paying reduces what `from` owes `to` — the same as `to` owing `from` that amount.
            add(lowOwesHigh, payment.to(), payment.from(), payment.amountMinor());
        }
        return new PairwiseBalances(lowOwesHigh);
    }

    /** Records "debtor owes creditor amount" in the low-owes-high orientation of the pair. */
    private static void add(Map<PairwiseBalances.UnorderedPair, Long> lowOwesHigh, UUID debtor, UUID creditor,
                            long amountMinor) {
        PairwiseBalances.UnorderedPair pair = PairwiseBalances.UnorderedPair.of(debtor, creditor);
        long signed = pair.low().equals(debtor) ? amountMinor : Math.negateExact(amountMinor);
        lowOwesHigh.merge(pair, signed, Math::addExact);
    }
}
