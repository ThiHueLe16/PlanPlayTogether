package com.planplaytogether.itinerary.domain;

/** One entry of {@code itinerary_events.links} (JSONB array): an http(s) URL with an optional label. */
public record EventLink(String label, String url) {
}
