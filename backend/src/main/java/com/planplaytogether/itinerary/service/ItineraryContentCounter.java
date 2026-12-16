package com.planplaytogether.itinerary.service;

import com.planplaytogether.itinerary.repository.EventPhotoRepository;
import com.planplaytogether.itinerary.repository.ItineraryEventRepository;
import com.planplaytogether.plan.PlanContentCounter;
import com.planplaytogether.plan.PlanContentKind;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Events and event photos for the plan deletion preview (non-deleted events only). */
@Component
public class ItineraryContentCounter implements PlanContentCounter {

    private final ItineraryEventRepository events;
    private final EventPhotoRepository photos;

    public ItineraryContentCounter(ItineraryEventRepository events, EventPhotoRepository photos) {
        this.events = events;
        this.photos = photos;
    }

    @Override
    public Map<PlanContentKind, Long> countByKind(UUID planId) {
        return Map.of(PlanContentKind.EVENTS, events.countActive(planId),
                PlanContentKind.PHOTOS, photos.countInPlan(planId));
    }
}
