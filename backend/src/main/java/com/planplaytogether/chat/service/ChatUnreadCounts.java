package com.planplaytogether.chat.service;

import com.planplaytogether.chat.repository.PlanUnreadRepository;
import com.planplaytogether.plan.PlanUnread;
import com.planplaytogether.plan.PlanUnreadCounts;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** {@code unread} on plans: one query for all plans of the page, per section, capped at 100 ("99+"). */
@Component
public class ChatUnreadCounts implements PlanUnreadCounts {

    private final PlanUnreadRepository unread;

    public ChatUnreadCounts(PlanUnreadRepository unread) {
        this.unread = unread;
    }

    @Override
    public Map<UUID, PlanUnread> unreadByPlan(UUID userId, Map<UUID, Instant> joinedAtByPlan) {
        return unread.unreadByPlan(userId, joinedAtByPlan);
    }
}
