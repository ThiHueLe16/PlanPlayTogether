package com.planplaytogether.itinerary.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonUnwrapped;
import com.planplaytogether.user.UserSummary;
import java.util.List;

/**
 * The contract's {@code EventDetail} (§7) = summary + notes, links, attendees (the listed people; empty when
 * {@code everyoneGoing}), creator and photos (oldest first). An event's expenses are listed by
 * {@code GET /plans/{planId}/expenses?eventId=}.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record EventDetailView(
        @JsonUnwrapped EventSummaryView summary,
        String notes,
        List<EventLinkView> links,
        List<UserSummary> attendees,
        UserSummary createdBy,
        List<EventPhotoView> photos) {
}
