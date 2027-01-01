package com.planplaytogether.plan.api.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** {@code POST /plans/{planId}/guests} and {@code PATCH /plans/{planId}/guests/{guestId}}; the name rules are checked by the service. */
public record GuestNameRequest(@NotNull @Size(max = 2000) String displayName) {
}
