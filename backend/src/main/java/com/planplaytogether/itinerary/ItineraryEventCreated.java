package com.planplaytogether.itinerary;

import java.util.UUID;

/** Published in the transaction that created an event. Chat posts a SYSTEM message and an activity signal. */
public record ItineraryEventCreated(UUID planId, UUID eventId, UUID actorId, String title) {
}
