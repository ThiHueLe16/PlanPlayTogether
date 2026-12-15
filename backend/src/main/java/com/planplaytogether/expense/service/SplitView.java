package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;

/** One participant's share; {@code sharesWeight} only for SHARES splits. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record SplitView(UserSummary user, Money share, Integer sharesWeight) {
}
