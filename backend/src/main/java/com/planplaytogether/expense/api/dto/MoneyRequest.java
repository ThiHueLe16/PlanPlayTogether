package com.planplaytogether.expense.api.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

/** The contract's {@code Money} in a request: integer minor units (≤ 10^12, a ceiling against overflow) + ISO code. */
public record MoneyRequest(
        @NotNull @Positive @Max(MoneyRequest.MAX_MINOR) Long amountMinor,
        @NotNull @Size(min = 3, max = 3) String currency) {

    public static final long MAX_MINOR = 1_000_000_000_000L;
}
