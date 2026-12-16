package com.planplaytogether.itinerary.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.itinerary.api.dto.SetAttendeesRequest;
import com.planplaytogether.itinerary.api.dto.UpdateEventRequest;
import com.planplaytogether.itinerary.service.EventChanges;
import com.planplaytogether.itinerary.service.EventDeletionView;
import com.planplaytogether.itinerary.service.EventDetailView;
import com.planplaytogether.itinerary.service.EventService;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** One event: read, edit, attendees, delete (contract §7). Membership is checked through the event's plan. */
@RestController
@RequestMapping("/api/v1/events/{eventId}")
public class EventController {

    private final EventService events;

    public EventController(EventService events) {
        this.events = events;
    }

    @GetMapping
    public EventDetailView detail(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId) {
        return events.detail(eventId, currentUser.id());
    }

    @PatchMapping
    public EventDetailView update(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId,
            @Valid @RequestBody UpdateEventRequest request) {
        return events.update(eventId, currentUser.id(), new EventChanges(request.dayDate(), request.startTime(),
                request.endTime(), request.title(), request.placeName(), request.address(), request.lat(),
                request.lng(), request.notes(),
                request.links() == null ? null : request.links().map(EventLinkRequests::toLinks),
                request.attendeeIds(), request.version()));
    }

    @PutMapping("/attendees")
    public EventDetailView setAttendees(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId,
            @Valid @RequestBody SetAttendeesRequest request) {
        return events.setAttendees(eventId, currentUser.id(), request.isEveryone(), request.userIds());
    }

    @PostMapping("/attendees/me")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void going(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId) {
        events.going(eventId, currentUser.id());
    }

    @DeleteMapping("/attendees/me")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void notGoing(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId) {
        events.notGoing(eventId, currentUser.id());
    }

    @DeleteMapping
    public EventDeletionView delete(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId,
            @RequestParam(defaultValue = "false") boolean deleteExpenses) {
        return events.delete(eventId, currentUser.id(), deleteExpenses);
    }
}
