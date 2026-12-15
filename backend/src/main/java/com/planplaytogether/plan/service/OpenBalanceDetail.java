package com.planplaytogether.plan.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;

/** One entry of {@code details.balances} in {@code 409 MEMBER_HAS_OPEN_BALANCE}: {@code {"with", "net"}}. */
public record OpenBalanceDetail(UserSummary with, Money net) {
}
