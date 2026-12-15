package com.planplaytogether.expense.repository;

import com.planplaytogether.common.money.FxRateSource;
import com.planplaytogether.expense.domain.SplitType;
import java.math.BigDecimal;
import java.time.Instant;
import java.util.UUID;

/** The columns of a non-deleted expense shown in {@code ExpenseSummary}/{@code ExpenseDetail}. */
public record ExpenseRow(UUID id, String title, UUID paidBy, long amountMinor, String currency, long originalAmountMinor,
        String originalCurrency, BigDecimal fxRate, FxRateSource fxRateSource, Instant fxRateAsOf, SplitType splitType,
        UUID eventId, UUID receiptMediaId, UUID createdBy, Instant createdAt, long version) {
}
