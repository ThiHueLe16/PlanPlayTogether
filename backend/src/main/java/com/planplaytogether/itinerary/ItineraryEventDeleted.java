package com.planplaytogether.itinerary;

import java.util.List;
import java.util.UUID;

/**
 * Published in the transaction that soft-deletes an event. {@code photoMediaIds}: media objects of the photos removed
 * with it (the media module deletes them); chat may post a SYSTEM message.
 */
public record ItineraryEventDeleted(UUID planId, UUID eventId, UUID actorId, List<UUID> photoMediaIds) {
}
