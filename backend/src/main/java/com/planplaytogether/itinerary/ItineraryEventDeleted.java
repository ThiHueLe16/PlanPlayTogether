package com.planplaytogether.itinerary;

import java.util.UUID;

/**
 * Published in the transaction that soft-deletes an event (its photos were removed and their files released in the
 * same transaction). {@code movedExpenses}/{@code deletedExpenses}: what happened to its expenses (moved to plan
 * level, or deleted with it); the expense module publishes no event of its own for them, so chat writes one message
 * and one set of signals however many expenses the event had.
 */
public record ItineraryEventDeleted(UUID planId, UUID eventId, UUID actorId, String title, int movedExpenses,
        int deletedExpenses) {
}
