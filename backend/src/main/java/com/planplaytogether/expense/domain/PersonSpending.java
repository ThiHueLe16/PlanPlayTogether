package com.planplaytogether.expense.domain;

import java.util.List;
import java.util.UUID;

/**
 * Where one person stands in a plan's spending, in plan-currency minor units. It always adds up:
 * {@code share = paidSoFar + stillToPay − toGetBack}, where {@code paidSoFar = paidForExpenses + paymentsSent −
 * paymentsReceived}. {@code owes} / {@code owedBy} are the open strict-pairwise balances behind {@code stillToPay} /
 * {@code toGetBack}. Everything is ≥ 0 except {@code paidSoFar}: it goes negative when an expense is deleted or
 * reduced after its payer was paid back for it.
 */
public record PersonSpending(
        UUID userId,
        long shareMinor,
        long paidForExpensesMinor,
        long paymentsSentMinor,
        long paymentsReceivedMinor,
        long paidSoFarMinor,
        long stillToPayMinor,
        long toGetBackMinor,
        List<PairBalance> owes,
        List<PairBalance> owedBy) {

    public PersonSpending {
        owes = List.copyOf(owes);
        owedBy = List.copyOf(owedBy);
    }
}
