package com.planplaytogether.itinerary.api;

import com.planplaytogether.itinerary.api.dto.EventLinkRequest;
import com.planplaytogether.itinerary.domain.EventLink;
import java.util.List;

/** Maps link request DTOs to the domain value (validated later by the service). */
final class EventLinkRequests {

    private EventLinkRequests() {
    }

    static List<EventLink> toLinks(List<EventLinkRequest> requests) {
        return requests == null ? null : requests.stream().map(link -> new EventLink(link.label(), link.url())).toList();
    }
}
