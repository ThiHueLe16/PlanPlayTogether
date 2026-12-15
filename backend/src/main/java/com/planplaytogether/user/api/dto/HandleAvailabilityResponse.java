package com.planplaytogether.user.api.dto;

import com.planplaytogether.user.service.HandleAvailability;

/** {@code GET /users/handle-availability} answer; {@code handle} is the normalized (lower-case) form. */
public record HandleAvailabilityResponse(String handle, boolean available) {

    public static HandleAvailabilityResponse from(HandleAvailability availability) {
        return new HandleAvailabilityResponse(availability.handle(), availability.available());
    }
}
