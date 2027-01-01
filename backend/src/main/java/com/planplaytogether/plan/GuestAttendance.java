package com.planplaytogether.plan;

import java.util.UUID;

/**
 * Extension point the <b>itinerary</b> module implements (it depends on plan): a removed guest is no longer "going"
 * to any event of the plan. Called in the removing transaction, with the plan row locked.
 */
public interface GuestAttendance {

    void dropAttendance(UUID planId, UUID guestId);
}
