package com.planplaytogether.expense.service;

import com.planplaytogether.expense.domain.SplitParticipant;
import com.planplaytogether.expense.domain.SplitType;
import java.util.List;
import java.util.UUID;

/**
 * An expense as the client sent it (create, or the full replacement of PATCH), before the service checks it.
 * {@code fx} is {@code null} when the expense is in the plan currency.
 */
public record ExpenseInput(String title, UUID eventId, UUID paidBy, long originalAmountMinor, String originalCurrency,
        FxInput fx, SplitType splitType, List<SplitParticipant> participants, UUID receiptMediaId) {
}
