package com.planplaytogether.itinerary;

import java.util.UUID;

/**
 * Extension point the <b>expense</b> module implements (it depends on itinerary, so itinerary cannot call it directly
 * without a module cycle): what happens to an event's expenses when the event is deleted (contract §7). Until it
 * exists there are no expenses, so both answer 0. Called inside the event-deletion transaction, which holds the plan's
 * {@code FOR SHARE} lock and the event's row lock; expense writes that link an event must lock that event row
 * ({@code FOR SHARE}) and re-check it is not deleted.
 */
public interface EventExpenseLinks {

    /** Moves the event's non-deleted expenses to plan level ({@code event_id = null}); @return how many. */
    int detachFromEvent(UUID planId, UUID eventId);

    /** Soft-deletes the event's non-deleted expenses (balances change accordingly); @return how many. */
    int deleteForEvent(UUID planId, UUID eventId, UUID actorId);
}
