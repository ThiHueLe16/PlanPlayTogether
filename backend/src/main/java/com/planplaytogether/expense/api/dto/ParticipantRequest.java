package com.planplaytogether.expense.api.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.PositiveOrZero;
import java.util.UUID;

/** One person sharing the cost: EQUAL sends only {@code userId}, EXACT {@code amountMinor}, SHARES {@code shares}. */
public record ParticipantRequest(
        @NotNull UUID userId,
        @PositiveOrZero @Max(MoneyRequest.MAX_MINOR) Long amountMinor,
        @Positive @Max(10_000) Integer shares) {
}
