package com.planplaytogether.plan.service;

import java.time.LocalDate;

/** Input of {@code POST /plans}; rules are applied in {@link PlanService}. */
public record NewPlan(
        String title,
        String description,
        String destination,
        LocalDate startDate,
        LocalDate endDate,
        String currency) {
}
