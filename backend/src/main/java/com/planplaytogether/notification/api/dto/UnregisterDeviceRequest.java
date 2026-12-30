package com.planplaytogether.notification.api.dto;

import jakarta.validation.constraints.NotBlank;

/** {@code POST /devices/unregister}: the token to forget. */
public record UnregisterDeviceRequest(@NotBlank String token) {

    @Override
    public String toString() {
        return "UnregisterDeviceRequest[]";
    }
}
