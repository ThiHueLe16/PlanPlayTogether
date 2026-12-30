package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;

/** One open debt in "who paid what": the other person (who is owed, or who owes) and the amount. */
public record SpendingDebtView(UserSummary person, Money amount) {
}
