package com.planplaytogether.notification.api.dto;

import com.planplaytogether.notification.domain.PushEnvironment;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;

/**
 * {@code PUT /devices}: the APNs device token (in the body, never the URL — URLs get logged) and which APNs
 * environment issued it (Debug builds: {@code SANDBOX}).
 */
public record RegisterDeviceRequest(@NotBlank String token, @NotNull PushEnvironment environment) {

    @Override
    public String toString() {
        return "RegisterDeviceRequest[" + environment + "]";
    }
}
