package com.planplaytogether.itinerary.api.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;

/**
 * {@code POST /plans/{planId}/events}. Sizes here are only ceilings against oversized bodies; the contract's limits
 * are checked by the service. {@code attendeeIds} absent or {@code null} = everyone is going.
 */
public record CreateEventRequest(
        LocalDate dayDate,
        LocalTime startTime,
        LocalTime endTime,
        @NotNull @Size(max = 1000) String title,
        @Size(max = 1000) String placeName,
        @Size(max = 3000) String address,
        BigDecimal lat,
        BigDecimal lng,
        @Size(max = 40000) String notes,
        @Size(max = 50) List<@NotNull @Valid EventLinkRequest> links,
        @Size(max = 1000) List<@NotNull UUID> attendeeIds) {
}
