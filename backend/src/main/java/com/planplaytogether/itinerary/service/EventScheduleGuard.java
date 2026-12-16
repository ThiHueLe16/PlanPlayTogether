package com.planplaytogether.itinerary.service;

import com.planplaytogether.itinerary.repository.ItineraryEventRepository;
import com.planplaytogether.plan.PlanScheduleGuard;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.springframework.stereotype.Component;

/**
 * Plan date changes must not strand events ({@code 422 EVENT_OUTSIDE_PLAN_DATES}). Runs under the plan's
 * {@code FOR UPDATE} lock; event writes hold {@code FOR SHARE} on the same row, so neither can overtake the other.
 */
@Component
public class EventScheduleGuard implements PlanScheduleGuard {

    private final ItineraryEventRepository events;

    public EventScheduleGuard(ItineraryEventRepository events) {
        this.events = events;
    }

    @Override
    public List<UUID> eventIdsOutside(UUID planId, LocalDate startDate, LocalDate endDate) {
        return events.findIdsOutside(planId, startDate, endDate);
    }
}
