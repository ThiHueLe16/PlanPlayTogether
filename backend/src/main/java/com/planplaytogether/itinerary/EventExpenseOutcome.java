package com.planplaytogether.itinerary;

/** What {@link EventExpenseLinks#releaseExpenses} did: expenses moved to plan level, and expenses deleted. */
public record EventExpenseOutcome(int moved, int deleted) {

    public static final EventExpenseOutcome NONE = new EventExpenseOutcome(0, 0);
}
