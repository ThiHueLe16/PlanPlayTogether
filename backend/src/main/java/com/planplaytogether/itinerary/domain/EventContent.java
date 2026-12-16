package com.planplaytogether.itinerary.domain;

import java.math.BigDecimal;
import java.util.List;

/** What an event is: validated, trimmed values ({@code EventFieldRules}); {@code links} never null. */
public record EventContent(String title, String placeName, String address, BigDecimal lat, BigDecimal lng,
        String notes, List<EventLink> links) {
}
