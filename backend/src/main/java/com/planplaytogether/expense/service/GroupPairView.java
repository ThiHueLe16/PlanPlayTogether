package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;

/** A non-zero pairwise balance in the plan: {@code from} owes {@code to} {@code amount}. */
public record GroupPairView(UserSummary from, UserSummary to, Money amount) {
}
