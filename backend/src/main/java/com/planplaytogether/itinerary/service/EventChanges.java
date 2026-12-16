package com.planplaytogether.itinerary.service;

import com.planplaytogether.itinerary.domain.EventLink;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

/**
 * {@code PATCH /events/{eventId}}: each field {@code null} = absent (unchanged), {@code Optional.empty()} = JSON
 * {@code null} (cleared; for {@code dayDate} = move to Ideas, for {@code attendeeIds} = everyone is going),
 * {@code Optional.of(v)} = set. {@code version} is the one the client edited.
 */
public record EventChanges(
        Optional<LocalDate> dayDate,
        Optional<LocalTime> startTime,
        Optional<LocalTime> endTime,
        Optional<String> title,
        Optional<String> placeName,
        Optional<String> address,
        Optional<BigDecimal> lat,
        Optional<BigDecimal> lng,
        Optional<String> notes,
        Optional<List<EventLink>> links,
        Optional<List<UUID>> attendeeIds,
        long version) {
}
