package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import java.time.Instant;
import java.util.UUID;

/** One line of a pair's audit trail; {@code effect} is signed from the caller's side (+ they owe me more). */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PairItemView(String type, UUID id, String title, Instant date, Money effect) {
}
