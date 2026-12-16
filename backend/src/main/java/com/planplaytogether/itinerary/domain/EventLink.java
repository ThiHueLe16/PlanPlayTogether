package com.planplaytogether.itinerary.domain;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;

/**
 * One entry of {@code itinerary_events.links} (JSONB array, stored as {@code {"label", "url"}}): an http(s) URL with
 * an optional label. Unknown properties are ignored so stored rows stay readable if the shape grows.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record EventLink(String label, String url) {
}
