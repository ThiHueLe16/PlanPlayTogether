package com.planplaytogether.notification.api.dto;

import jakarta.validation.constraints.NotNull;

/** {@code PUT /plans/{id}/notifications}. */
public record PlanNotificationSettingsRequest(@NotNull Boolean muted) {
}
