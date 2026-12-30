package com.planplaytogether.plan;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

/** Extension point the <b>chat</b> module implements; without it everything reads as seen. */
public interface PlanUnreadCounts {

    /**
     * Unread counts per plan for this user; absent = nothing unread. One query for all plans. {@code joinedAtByPlan}
     * is the user's (latest) join time per plan: nothing from before it counts as unread.
     */
    Map<UUID, PlanUnread> unreadByPlan(UUID userId, Map<UUID, Instant> joinedAtByPlan);
}
