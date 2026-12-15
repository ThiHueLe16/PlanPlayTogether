package com.planplaytogether.itinerary;

import java.util.UUID;

/**
 * Published in the transaction that soft-deletes an event (its photos were removed and their files released in the
 * same transaction). Chat may post a SYSTEM message.
 */
public record ItineraryEventDeleted(UUID planId, UUID eventId, UUID actorId) {
}
