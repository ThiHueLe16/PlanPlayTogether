package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import java.util.List;

/** The {@code me} part of the balances response: my overall net, its two sides, and every other ACTIVE member. */
public record MyBalanceView(Money net, Money totalOwedToMe, Money totalIOwe, List<MemberBalanceItemView> members) {
}
