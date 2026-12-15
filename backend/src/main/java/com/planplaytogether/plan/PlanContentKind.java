package com.planplaytogether.plan;

/** What a plan contains, as counted for the deletion preview ({@code GET /plans/{planId}/deletion-preview}). */
public enum PlanContentKind {
    EVENTS,
    PHOTOS,
    EXPENSES,
    MESSAGES
}
