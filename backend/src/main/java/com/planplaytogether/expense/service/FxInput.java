package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.FxRateSource;
import java.time.Instant;

/** The {@code fx} part of an expense request, unchecked: rate as the contract's decimal string. */
public record FxInput(String rate, FxRateSource source, Instant asOf) {
}
