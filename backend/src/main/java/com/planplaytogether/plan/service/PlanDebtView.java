package com.planplaytogether.plan.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;

/** One open balance in the deletion preview: {@code from} owes {@code to} {@code amount} (plan currency, > 0). */
public record PlanDebtView(UserSummary from, UserSummary to, Money amount) {
}
