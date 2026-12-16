package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.util.List;

/** {@code GET /plans/{planId}/balances/with/{userId}}: my net with one person and the items behind it. */
public record PairBalanceView(UserSummary with, Money net, List<PairItemView> items) {
}
