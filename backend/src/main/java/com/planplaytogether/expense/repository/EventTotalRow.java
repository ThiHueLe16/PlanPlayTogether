package com.planplaytogether.expense.repository;

import java.util.UUID;

/** The sum of one event's non-deleted expenses, in plan-currency minor units. */
public record EventTotalRow(UUID eventId, long totalMinor) {
}
