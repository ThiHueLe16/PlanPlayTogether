package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.util.List;

/**
 * One person in {@code GET /plans/{planId}/spending} (contract §8). {@code share = paidSoFar + stillToPay −
 * toGetBack}; {@code owes} lists whom they still have to pay, {@code owedBy} who still has to pay them.
 */
public record PersonSpendingView(
        UserSummary user,
        Money share,
        Money paidForExpenses,
        Money paymentsSent,
        Money paymentsReceived,
        Money paidSoFar,
        Money stillToPay,
        Money toGetBack,
        List<SpendingDebtView> owes,
        List<SpendingDebtView> owedBy) {
}
