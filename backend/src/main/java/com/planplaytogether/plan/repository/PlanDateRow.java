package com.planplaytogether.plan.repository;

/** One row of a date-ordered "my plans" page: the plan's card fields and its position in the order. */
public record PlanDateRow(PlanCardRow card, PlanListKey key) {
}
