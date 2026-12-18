package com.planplaytogether.plan;

/**
 * What a member hasn't seen in a plan, per section (contract §6): chat messages from others, and itinerary events /
 * expenses and payments others changed. Each count is capped at 100 (clients show "99+").
 */
public record PlanUnread(int chat, int itinerary, int expenses) {

    public static final PlanUnread NONE = new PlanUnread(0, 0, 0);

    /** The plan list's single badge. */
    public int total() {
        return chat + itinerary + expenses;
    }
}
