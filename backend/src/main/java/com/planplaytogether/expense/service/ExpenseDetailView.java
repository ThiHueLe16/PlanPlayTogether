package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonUnwrapped;
import com.planplaytogether.expense.domain.SplitType;
import com.planplaytogether.user.UserSummary;
import java.util.List;

/**
 * The contract's {@code ExpenseDetail} (§8) = summary + split type, the participants' shares (in user-id order) and
 * the creator. {@code receiptUrl} comes with the media module.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ExpenseDetailView(
        @JsonUnwrapped ExpenseSummaryView summary,
        SplitType splitType,
        List<SplitView> splits,
        UserSummary createdBy) {
}
