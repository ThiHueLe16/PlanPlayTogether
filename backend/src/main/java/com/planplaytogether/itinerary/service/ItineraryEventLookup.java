package com.planplaytogether.itinerary.service;

import com.planplaytogether.itinerary.ItineraryEvents;
import com.planplaytogether.itinerary.repository.ItineraryEventRepository;
import java.util.Collection;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/** Implements the exported {@link ItineraryEvents}. */
@Service
public class ItineraryEventLookup implements ItineraryEvents {

    private final ItineraryEventRepository events;

    public ItineraryEventLookup(ItineraryEventRepository events) {
        this.events = events;
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void lockActiveEvent(UUID planId, UUID eventId) {
        events.lockActiveShared(eventId, planId).orElseThrow(EventService::notFound);
    }

    @Override
    @Transactional(readOnly = true)
    public Map<UUID, String> titlesOf(Collection<UUID> eventIds) {
        Map<UUID, String> titles = new HashMap<>();
        if (!eventIds.isEmpty()) {
            events.findTitles(eventIds).forEach(row -> titles.put(row.id(), row.title()));
        }
        return titles;
    }
}
