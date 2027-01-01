package com.planplaytogether.itinerary.service;

import com.planplaytogether.itinerary.repository.EventAttendeeRepository;
import com.planplaytogether.plan.GuestAttendance;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** A removed guest is no longer "going" to any event of the plan. */
@Component
public class ItineraryGuestAttendance implements GuestAttendance {

    private final EventAttendeeRepository attendees;

    public ItineraryGuestAttendance(EventAttendeeRepository attendees) {
        this.attendees = attendees;
    }

    @Override
    public void dropAttendance(UUID planId, UUID guestId) {
        attendees.removeFromPlan(planId, guestId);
    }
}
