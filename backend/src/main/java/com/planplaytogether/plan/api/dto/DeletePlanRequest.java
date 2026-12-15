package com.planplaytogether.plan.api.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** {@code DELETE /plans/{planId}} body: the plan title, typed by the owner to confirm. */
public record DeletePlanRequest(@NotNull @Size(max = 2000) String confirmTitle) {
}
