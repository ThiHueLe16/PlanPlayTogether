package com.planplaytogether.itinerary.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.itinerary.api.dto.CreateEventRequest;
import com.planplaytogether.itinerary.service.EventDetailView;
import com.planplaytogether.itinerary.service.EventInput;
import com.planplaytogether.itinerary.service.EventService;
import com.planplaytogether.itinerary.service.ItineraryService;
import com.planplaytogether.itinerary.service.ItineraryView;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** The plan's itinerary and creating events in it (contract §7). */
@RestController
@RequestMapping("/api/v1/plans/{planId}")
public class ItineraryController {

    private final ItineraryService itinerary;
    private final EventService events;

    public ItineraryController(ItineraryService itinerary, EventService events) {
        this.itinerary = itinerary;
        this.events = events;
    }

    @GetMapping("/itinerary")
    public ItineraryView itinerary(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return itinerary.itinerary(planId, currentUser.id());
    }

    @PostMapping("/events")
    @ResponseStatus(HttpStatus.CREATED)
    public EventDetailView create(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody CreateEventRequest request) {
        return events.create(planId, currentUser.id(), new EventInput(request.dayDate(), request.startTime(),
                request.endTime(), request.title(), request.placeName(), request.address(), request.lat(),
                request.lng(), request.notes(), EventLinkRequests.toLinks(request.links()), request.attendeeIds()));
    }
}
