package com.planplaytogether.itinerary.repository;

import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.UUID;

/** The columns of a non-deleted event shown in {@code EventSummary}; {@code linkCount} from the JSONB array. */
public record EventSummaryRow(UUID id, LocalDate dayDate, LocalTime startTime, LocalTime endTime, String title,
        String placeName, String address, BigDecimal lat, BigDecimal lng, int linkCount, boolean everyoneAttends,
        long version) {
}
