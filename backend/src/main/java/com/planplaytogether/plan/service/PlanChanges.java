package com.planplaytogether.plan.service;

import java.time.LocalDate;
import java.util.Optional;
import java.util.UUID;

/**
 * {@code PATCH /plans/{planId}} with PATCH semantics per field: {@code null} = absent (unchanged),
 * {@code Optional.empty()} = JSON {@code null} (clear), value = set. {@code version} is the one the client edited.
 */
public record PlanChanges(
        Optional<String> title,
        Optional<String> description,
        Optional<String> destination,
        Optional<LocalDate> startDate,
        Optional<LocalDate> endDate,
        Optional<String> currency,
        Optional<UUID> coverMediaId,
        long version) {
}
