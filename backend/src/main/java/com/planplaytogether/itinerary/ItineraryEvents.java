package com.planplaytogether.itinerary;

import java.util.Collection;
import java.util.Map;
import java.util.UUID;

/** What other modules (expense) need to know about events. */
public interface ItineraryEvents {

    /**
     * Locks the event row {@code FOR SHARE} until the caller's transaction ends (one must be active) — an event being
     * deleted waits, or is already gone.
     *
     * @throws com.planplaytogether.common.error.DomainException {@code 404 EVENT_NOT_FOUND} if the event does not
     *     exist, is deleted, or belongs to another plan
     */
    void lockActiveEvent(UUID planId, UUID eventId);

    /** Titles of the given non-deleted events; deleted or unknown ids are absent. */
    Map<UUID, String> titlesOf(Collection<UUID> eventIds);
}
