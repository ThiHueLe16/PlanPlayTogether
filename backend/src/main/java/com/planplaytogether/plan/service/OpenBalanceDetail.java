package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.util.UUID;

/**
 * One entry of {@code details.balances} in {@code 409 MEMBER_HAS_OPEN_BALANCE}:
 * {@code {"with", "net", "pendingSettlementId"?}}.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record OpenBalanceDetail(UserSummary with, Money net, UUID pendingSettlementId) {
}
