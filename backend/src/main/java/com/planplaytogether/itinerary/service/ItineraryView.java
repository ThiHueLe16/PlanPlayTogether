package com.planplaytogether.itinerary.service;

import java.util.List;

/** {@code GET /plans/{planId}/itinerary}: one entry per plan day (also empty days), then the Ideas bucket. */
public record ItineraryView(List<ItineraryDayView> days, List<EventSummaryView> ideas) {
}
