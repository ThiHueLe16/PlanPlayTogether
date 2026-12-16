package com.planplaytogether.itinerary.api.dto;

import jakarta.validation.constraints.AssertTrue;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.UUID;

/**
 * {@code PUT /events/{eventId}/attendees}: either {@code {"everyone": true}} or {@code {"userIds": [...]}} (an empty
 * list = nobody is going), not both.
 */
public record SetAttendeesRequest(Boolean everyone, @Size(max = 1000) List<@NotNull UUID> userIds) {

    @AssertTrue(message = "send either \"everyone\": true or \"userIds\"")
    boolean isUserIds() {
        return Boolean.TRUE.equals(everyone) ? userIds == null : userIds != null && everyone == null;
    }

    public boolean isEveryone() {
        return Boolean.TRUE.equals(everyone);
    }
}
