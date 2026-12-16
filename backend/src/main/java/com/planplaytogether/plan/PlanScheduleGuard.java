package com.planplaytogether.plan;

import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

/**
 * Extension point the <b>itinerary</b> module implements: which non-deleted events would fall outside new plan dates
 * ({@code 422 EVENT_OUTSIDE_PLAN_DATES}). Until it exists no events can exist, so nothing is checked.
 */
public interface PlanScheduleGuard {

    List<UUID> eventIdsOutside(UUID planId, LocalDate startDate, LocalDate endDate);
}
