package com.planplaytogether.expense.api.dto;

import com.planplaytogether.common.money.FxRateSource;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.Instant;

/** The rate the user confirmed: decimal string (format checked by the service), source and optional date. */
public record FxRequest(
        @NotNull @Size(max = 32) String rate,
        @NotNull FxRateSource source,
        Instant asOf) {
}
