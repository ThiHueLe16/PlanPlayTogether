package com.planplaytogether.itinerary.service;

import com.fasterxml.jackson.annotation.JsonFormat;
import com.fasterxml.jackson.annotation.JsonInclude;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.UUID;

/**
 * The contract's {@code EventSummary} (§7). {@code attendeeCount}: ACTIVE members going (all of them when
 * {@code everyoneGoing}). {@code expenseTotal} is added with the expense module.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record EventSummaryView(
        UUID id,
        LocalDate dayDate,
        @JsonFormat(pattern = "HH:mm") LocalTime startTime,
        @JsonFormat(pattern = "HH:mm") LocalTime endTime,
        String title,
        String placeName,
        String address,
        BigDecimal lat,
        BigDecimal lng,
        int linkCount,
        long photoCount,
        int attendeeCount,
        boolean everyoneGoing,
        long version) {
}
