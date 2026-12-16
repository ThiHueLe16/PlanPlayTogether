package com.planplaytogether.plan.api.dto;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;

/** {@code POST /plans/{planId}/invites} body: lifetime 1–720 h, optional use limit (absent = unlimited). */
public record CreateInviteRequest(
        @NotNull @Min(1) @Max(720) Integer expiresInHours,
        @Min(1) @Max(1000) Integer maxUses) {
}
