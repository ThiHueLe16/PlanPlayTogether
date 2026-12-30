package com.planplaytogether.plan.domain;

/**
 * Which of my plans {@code GET /plans?status=} keeps, compared by calendar day with the caller's {@code today}
 * (contract §6). Every plan has a start and an end date, so there is no "undated" status.
 */
public enum PlanStatusFilter {
    ALL,
    /** {@code startDate <= today <= endDate}. */
    ONGOING,
    /** {@code startDate > today}. */
    UPCOMING,
    /** {@code endDate < today}. */
    PAST
}
