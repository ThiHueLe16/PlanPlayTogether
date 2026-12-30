package com.planplaytogether.notification.repository;

import java.util.Collection;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code plan_push_mutes}: plans a member gets no pushes for. */
@Repository
public class PlanPushMuteRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public PlanPushMuteRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public boolean isMuted(UUID planId, UUID userId) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM plan_push_mutes WHERE plan_id = :planId AND user_id = :userId)",
                Map.of("planId", planId, "userId", userId), Boolean.class));
    }

    public void setMuted(UUID planId, UUID userId, boolean muted) {
        Map<String, Object> params = Map.of("planId", planId, "userId", userId);
        if (muted) {
            jdbc.update("""
                    INSERT INTO plan_push_mutes (plan_id, user_id) VALUES (:planId, :userId)
                    ON CONFLICT DO NOTHING""", params);
        } else {
            jdbc.update("DELETE FROM plan_push_mutes WHERE plan_id = :planId AND user_id = :userId", params);
        }
    }

    /** Which of these users muted the plan. */
    public Set<UUID> mutedAmong(UUID planId, Collection<UUID> userIds) {
        Set<UUID> muted = new HashSet<>();
        if (userIds.isEmpty()) {
            return muted;
        }
        jdbc.query("SELECT user_id FROM plan_push_mutes WHERE plan_id = :planId AND user_id IN (:ids)",
                Map.of("planId", planId, "ids", userIds), rs -> {
                    muted.add(rs.getObject("user_id", UUID.class));
                });
        return muted;
    }
}
