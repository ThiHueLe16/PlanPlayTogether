package com.planplaytogether.notification.repository;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushEnvironment;
import com.planplaytogether.notification.domain.PushTargetType;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code push_outbox}: notifications waiting to be sent, one per recipient device. */
@Repository
public class PushOutboxRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public PushOutboxRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public void enqueue(UUID notificationId, String token, UUID userId, UUID planId, String title, String body,
            PushTargetType targetType, UUID targetId, Instant now) {
        Map<String, Object> params = new HashMap<>();
        params.put("notificationId", notificationId);
        params.put("token", token);
        params.put("userId", userId);
        params.put("planId", planId);
        params.put("title", title);
        params.put("body", body);
        params.put("targetType", targetType.name());
        params.put("targetId", targetId);
        params.put("now", Timestamp.from(now));
        jdbc.update("""
                INSERT INTO push_outbox (notification_id, token, user_id, plan_id, title, body, target_type, target_id,
                                         next_attempt_at, created_at)
                VALUES (:notificationId, :token, :userId, :planId, :title, :body, :targetType, :targetId, :now, :now)
                """, params);
    }

    /**
     * Claims due rows, oldest first: one short statement moves them to {@code leaseUntil}, so other nodes (and the
     * next run) leave them alone while they are sent outside any transaction. A crash lets the lease run out — the
     * row is sent again (at least once).
     */
    public List<PushOutboxRow> claimDue(Instant now, Instant leaseUntil, int limit) {
        return jdbc.query("""
                UPDATE push_outbox o SET next_attempt_at = :leaseUntil
                FROM push_devices d
                WHERE d.token = o.token AND o.id IN (
                    SELECT id FROM push_outbox WHERE next_attempt_at <= :now
                    ORDER BY next_attempt_at, id LIMIT :limit FOR UPDATE SKIP LOCKED)
                RETURNING o.id, o.notification_id, o.token, d.environment, o.user_id, o.plan_id, o.title, o.body,
                          o.target_type, o.target_id, o.attempts,
                          EXISTS (SELECT 1 FROM plan_push_mutes m
                                  WHERE m.plan_id = o.plan_id AND m.user_id = o.user_id) AS muted""",
                Map.of("now", Timestamp.from(now), "leaseUntil", Timestamp.from(leaseUntil), "limit", limit),
                (rs, row) -> new PushOutboxRow(rs.getLong("id"), rs.getObject("notification_id", UUID.class),
                        new PushDevice(rs.getString("token"), PushEnvironment.valueOf(rs.getString("environment"))),
                        rs.getObject("user_id", UUID.class), rs.getObject("plan_id", UUID.class),
                        rs.getString("title"), rs.getString("body"),
                        PushTargetType.valueOf(rs.getString("target_type")), rs.getObject("target_id", UUID.class),
                        rs.getInt("attempts"), rs.getBoolean("muted")));
    }

    public void delete(long id) {
        jdbc.update("DELETE FROM push_outbox WHERE id = :id", Map.of("id", id));
    }

    /** A failed send: one attempt more, next try at {@code next}. */
    public void retryAt(long id, Instant next) {
        jdbc.update("UPDATE push_outbox SET attempts = attempts + 1, next_attempt_at = :next WHERE id = :id",
                Map.of("id", id, "next", Timestamp.from(next)));
    }

    /** Hands claimed rows back without counting an attempt (the provider refused our credentials). */
    public void release(Collection<Long> ids, Instant next) {
        if (ids.isEmpty()) {
            return;
        }
        jdbc.update("UPDATE push_outbox SET next_attempt_at = :next WHERE id IN (:ids)",
                Map.of("ids", ids, "next", Timestamp.from(next)));
    }
}
