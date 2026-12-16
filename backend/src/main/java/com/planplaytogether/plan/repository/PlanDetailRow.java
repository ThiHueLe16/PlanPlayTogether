package com.planplaytogether.plan.repository;

import java.time.LocalDate;
import java.util.UUID;

/** The columns of a non-deleted plan shown in {@code PlanDetail}. */
public record PlanDetailRow(
        UUID id,
        String title,
        String description,
        String destination,
        LocalDate startDate,
        LocalDate endDate,
        String currency,
        UUID coverMediaId,
        UUID createdBy,
        long version) {
}
