package com.planplaytogether.itinerary.service;

import java.time.LocalDate;
import java.util.List;

/** One plan day and its events, sorted by start time (untimed last). */
public record ItineraryDayView(LocalDate date, List<EventSummaryView> events) {
}
