package com.planplaytogether.itinerary;

import java.util.UUID;

/**
 * Extension point the <b>expense</b> module implements (it depends on itinerary, so itinerary cannot call it directly
 * without a module cycle): what happens to an event's expenses when the event is deleted (contract §7). Until it
 * exists there are no expenses. Called inside the event-deletion transaction, which holds the plan's {@code FOR SHARE}
 * lock and the event's row lock; expense writes that link an event lock that event row {@code FOR SHARE} first.
 */
public interface EventExpenseLinks {

    /**
     * Unlinks the event's non-deleted expenses. With {@code delete}, each expense {@code actorId} may delete under the
     * expense rules (creator, payer or plan OWNER; no former member involved) is soft-deleted instead; every other one
     * is moved to plan level (never silently kept on a deleted event).
     */
    EventExpenseOutcome releaseExpenses(UUID planId, UUID eventId, UUID actorId, boolean delete);
}
