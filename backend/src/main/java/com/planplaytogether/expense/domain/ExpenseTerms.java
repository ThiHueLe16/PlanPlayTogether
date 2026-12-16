package com.planplaytogether.expense.domain;

import com.planplaytogether.common.money.FxSnapshot;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;

/**
 * Everything about an expense that affects balances: payer, FX snapshot, split type and the computed shares (in
 * {@link UserIdOrder}). Once a former member is involved these can no longer change ({@code EXPENSE_HAS_FORMER_MEMBER}).
 */
public record ExpenseTerms(UUID paidBy, FxSnapshot snapshot, SplitType splitType, List<SplitShare> shares) {

    public ExpenseTerms {
        shares = List.copyOf(shares);
    }

    /** The payer and every participant. */
    public Set<UUID> people() {
        Set<UUID> people = new HashSet<>();
        people.add(paidBy);
        shares.forEach(share -> people.add(share.userId()));
        return people;
    }
}
