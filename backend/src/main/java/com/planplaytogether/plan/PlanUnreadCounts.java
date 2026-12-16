package com.planplaytogether.plan;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

/** Extension point the <b>chat</b> module implements; until then every {@code unreadCount} is 0. */
public interface PlanUnreadCounts {

    /**
     * Unread chat messages per plan for this user; absent = 0. One query for all plans. {@code joinedAtByPlan} is the
     * user's (latest) join time per plan: messages from before it never count as unread.
     */
    Map<UUID, Integer> unreadByPlan(UUID userId, Map<UUID, Instant> joinedAtByPlan);
}
