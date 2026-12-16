package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonUnwrapped;
import com.planplaytogether.expense.domain.SplitType;
import com.planplaytogether.user.UserSummary;
import java.util.List;
import java.util.UUID;

/**
 * The contract's {@code ExpenseDetail} (§8) = summary + split type, the participants' shares (in user-id order) and
 * the creator. With a receipt: {@code receiptMediaId} (send it back in PATCH to keep the receipt — PATCH replaces the
 * whole expense) and {@code receiptUrl} (pre-signed, 15 min).
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ExpenseDetailView(
        @JsonUnwrapped ExpenseSummaryView summary,
        SplitType splitType,
        List<SplitView> splits,
        UUID receiptMediaId,
        String receiptUrl,
        UserSummary createdBy) {
}
