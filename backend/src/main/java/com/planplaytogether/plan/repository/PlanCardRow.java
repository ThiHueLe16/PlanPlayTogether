package com.planplaytogether.plan.repository;

import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/** One row of "my plans": the plan's card fields plus my {@code joined_at} (the keyset sort key). */
public record PlanCardRow(
        UUID id,
        String title,
        String destination,
        LocalDate startDate,
        LocalDate endDate,
        String currency,
        UUID coverMediaId,
        Instant joinedAt) {
}
