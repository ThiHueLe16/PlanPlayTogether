package com.planplaytogether.itinerary.service;

import com.fasterxml.jackson.annotation.JsonInclude;

/** One link of an event: {@code {"label"?, "url"}}. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record EventLinkView(String label, String url) {
}
