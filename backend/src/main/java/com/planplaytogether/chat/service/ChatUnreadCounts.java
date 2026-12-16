package com.planplaytogether.chat.service;

import com.planplaytogether.chat.repository.ChatReadStateRepository;
import com.planplaytogether.plan.PlanUnreadCounts;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** {@code unreadCount} on the plan list: one query for all plans of the page, capped at 100 ("99+"). */
@Component
public class ChatUnreadCounts implements PlanUnreadCounts {

    private final ChatReadStateRepository readStates;

    public ChatUnreadCounts(ChatReadStateRepository readStates) {
        this.readStates = readStates;
    }

    @Override
    public Map<UUID, Integer> unreadByPlan(UUID userId, Map<UUID, Instant> joinedAtByPlan) {
        return readStates.unreadByPlan(userId, joinedAtByPlan);
    }
}
