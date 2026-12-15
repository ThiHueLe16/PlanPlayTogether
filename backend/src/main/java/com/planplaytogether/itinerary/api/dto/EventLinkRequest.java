package com.planplaytogether.itinerary.api.dto;

import jakarta.validation.constraints.Size;

/** One link in an event request; the real rules (http(s), lengths) are checked by the service. */
public record EventLinkRequest(@Size(max = 1000) String label, @Size(max = 10000) String url) {
}
