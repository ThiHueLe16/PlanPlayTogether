package com.planplaytogether.plan;

import java.util.Map;
import java.util.UUID;

/**
 * Extension point for the deletion preview: itinerary (events, photos), expense (expenses) and chat (messages) each
 * implement it for the content they own (they depend on plan, so plan cannot call them directly without a module
 * cycle). Plan adds up every implementation; a kind nobody reports counts as 0. Count only what the owner would lose
 * that is not already soft-deleted.
 */
public interface PlanContentCounter {

    Map<PlanContentKind, Long> countByKind(UUID planId);
}
