package com.planplaytogether.itinerary.service;

import com.planplaytogether.itinerary.domain.EventLink;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;

/**
 * A new event as sent ({@code POST /plans/{planId}/events}), not yet validated. {@code attendeeIds == null} =
 * everyone is going; a list (possibly empty) = exactly those people.
 */
public record EventInput(LocalDate dayDate, LocalTime startTime, LocalTime endTime, String title, String placeName,
        String address, BigDecimal lat, BigDecimal lng, String notes, List<EventLink> links, List<UUID> attendeeIds) {
}
