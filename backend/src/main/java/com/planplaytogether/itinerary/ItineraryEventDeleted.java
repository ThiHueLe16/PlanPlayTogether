package com.planplaytogether.itinerary;

import java.util.List;
import java.util.UUID;

/**
 * Published in the transaction that soft-deletes an event. {@code photoMediaIds}: media objects of the photos removed
 * with it (the media module deletes them); chat may post a SYSTEM message.
 * <p>The photo rows are gone once this is published, so these ids exist nowhere else: whoever adds event photos
 * (media module) must ship an {@code @ApplicationModuleListener} for this event with them — the publication registry
 * only records publications for listeners that exist when the event is published.
 */
public record ItineraryEventDeleted(UUID planId, UUID eventId, UUID actorId, List<UUID> photoMediaIds) {
}
