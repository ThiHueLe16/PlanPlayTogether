package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.FxRateSource;
import java.time.Instant;

/** The contract's {@code FxSnapshot} (§2): the rate as a decimal string with 8 decimals. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record FxView(String rate, FxRateSource source, Instant asOf) {
}
