package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import java.util.List;

/** {@code GET /plans/{planId}/spending} (contract §8, "Spending response"). */
public record PlanSpendingView(String currency, Money total, List<PersonSpendingView> members) {
}
