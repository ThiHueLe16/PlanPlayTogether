package com.planplaytogether.itinerary;

import java.util.UUID;

/**
 * Published in the transaction that changed an event: its fields, who is going, or its photos. Chat sends an
 * activity signal (no SYSTEM message: edits would flood the chat).
 */
public record ItineraryEventChanged(UUID planId, UUID eventId, UUID actorId) {
}
