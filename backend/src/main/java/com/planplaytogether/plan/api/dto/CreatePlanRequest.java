package com.planplaytogether.plan.api.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;
import java.util.UUID;

/**
 * {@code POST /plans} body. {@code @Size} values are only ceilings against huge bodies; the real rules (trimming,
 * code-point lengths, date order and span, currency allowlist) are applied in the service.
 */
public record CreatePlanRequest(
        @NotNull @Size(max = 1000) String title,
        @Size(max = 10000) String description,
        @Size(max = 1000) String destination,
        @NotNull LocalDate startDate,
        @NotNull LocalDate endDate,
        @NotNull @Size(max = 10) String currency,
        UUID coverMediaId) {
}
