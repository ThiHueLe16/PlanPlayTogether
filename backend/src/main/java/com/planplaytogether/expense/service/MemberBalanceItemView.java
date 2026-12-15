package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.util.UUID;

/** My net with one other member (+ they owe me); {@code pendingSettlementId} while a settlement between us waits. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record MemberBalanceItemView(UserSummary user, Money net, UUID pendingSettlementId) {
}
