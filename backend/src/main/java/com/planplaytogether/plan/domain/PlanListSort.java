package com.planplaytogether.plan.domain;

/** How {@code GET /plans?sort=} orders my plans by their dates (contract §6). */
public enum PlanListSort {
    /** Ongoing and upcoming first (soonest start first), then past ones (most recently ended first). */
    SMART,
    /** By start date, earliest first. */
    OLDEST_FIRST,
    /** By start date, latest first. */
    NEWEST_FIRST
}
