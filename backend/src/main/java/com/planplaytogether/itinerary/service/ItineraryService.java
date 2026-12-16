package com.planplaytogether.itinerary.service;

import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** {@code GET /plans/{planId}/itinerary}: every plan day (also empty ones) with its events, plus the Ideas bucket. */
@Service
public class ItineraryService {

    private final PlanAccessGuard access;
    private final EventViewAssembler views;

    public ItineraryService(PlanAccessGuard access, EventViewAssembler views) {
        this.access = access;
        this.views = views;
    }

    @Transactional(readOnly = true)
    public ItineraryView itinerary(UUID planId, UUID userId) {
        PlanAccess plan = access.requireActiveMember(planId, userId);
        Map<LocalDate, List<EventSummaryView>> days = new TreeMap<>();
        for (LocalDate day = plan.startDate(); !day.isAfter(plan.endDate()); day = day.plusDays(1)) {
            days.put(day, new ArrayList<>());
        }
        List<EventSummaryView> ideas = new ArrayList<>();
        for (EventSummaryView event : views.summariesOf(planId, plan.currency())) {   // already in day order
            if (event.dayDate() == null) {
                ideas.add(event);
            } else {
                // Dates are kept within the plan (EVENT_OUTSIDE_PLAN_DATES); never drop an event if one slips out.
                days.computeIfAbsent(event.dayDate(), day -> new ArrayList<>()).add(event);
            }
        }
        return new ItineraryView(
                days.entrySet().stream().map(day -> new ItineraryDayView(day.getKey(), day.getValue())).toList(),
                ideas);
    }
}
