package com.planplaytogether.plan.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** {@code DELETE /plans/{planId}} body: the plan title, typed by the owner to confirm. */
public record DeletePlanRequest(@NotBlank @Size(max = 1000) String confirmTitle) {
}
