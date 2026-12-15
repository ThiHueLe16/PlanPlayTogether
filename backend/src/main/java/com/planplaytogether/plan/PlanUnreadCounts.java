package com.planplaytogether.plan;

import java.util.Collection;
import java.util.Map;
import java.util.UUID;

/** Extension point the <b>chat</b> module implements; until then every {@code unreadCount} is 0. */
public interface PlanUnreadCounts {

    /** Unread chat messages per plan for this user; absent = 0. One query for all plans. */
    Map<UUID, Integer> unreadByPlan(UUID userId, Collection<UUID> planIds);
}
