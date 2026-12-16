package com.planplaytogether.expense.service;

import java.util.List;

/** {@code GET /plans/{planId}/balances} (contract §8, "Balances response"). */
public record BalancesView(String currency, MyBalanceView me, List<GroupPairView> groupPairs) {
}
