package com.planplaytogether.chat.repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code chat_read_states}: the newest message each member has read per plan; markers only move forward. */
@Repository
public class ChatReadStateRepository {

    /** Unread counts stop at this value; clients show "99+". */
    public static final int UNREAD_CAP = 100;

    private final JdbcTemplate jdbc;

    public ChatReadStateRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Moves the marker to this message unless the stored one is newer (out-of-order calls from several devices). */
    public void markRead(UUID planId, UUID userId, UUID messageId, Instant messageCreatedAt) {
        jdbc.update("""
                INSERT INTO chat_read_states (plan_id, user_id, last_read_message_id, last_read_at)
                VALUES (?, ?, ?, ?)
                ON CONFLICT (plan_id, user_id) DO UPDATE
                    SET last_read_message_id = EXCLUDED.last_read_message_id, last_read_at = EXCLUDED.last_read_at
                    WHERE (chat_read_states.last_read_at, chat_read_states.last_read_message_id)
                        < (EXCLUDED.last_read_at, EXCLUDED.last_read_message_id)""",
                planId, userId, messageId, Timestamp.from(messageCreatedAt));
    }

    /**
     * Per plan: messages newer than the read marker and the user's join time, not sent by the user (nor SYSTEM
     * messages about the user's own membership); one query,
     * each count capped at {@link #UNREAD_CAP}. Plans with none are absent.
     */
    public Map<UUID, Integer> unreadByPlan(UUID userId, Map<UUID, Instant> joinedAtByPlan) {
        Map<UUID, Integer> unread = new HashMap<>();
        if (joinedAtByPlan.isEmpty()) {
            return unread;
        }
        String[] planIds = joinedAtByPlan.keySet().stream().map(UUID::toString).toArray(String[]::new);
        String[] joinedAt = joinedAtByPlan.keySet().stream()
                .map(id -> joinedAtByPlan.get(id).toString()).toArray(String[]::new);
        jdbc.query("""
                SELECT j.plan_id, u.n
                FROM unnest(?::uuid[], ?::timestamptz[]) AS j(plan_id, joined_at)
                LEFT JOIN chat_read_states r ON r.plan_id = j.plan_id AND r.user_id = ?
                CROSS JOIN LATERAL (
                    SELECT count(*) AS n FROM (
                        SELECT 1 FROM chat_messages c
                        WHERE c.plan_id = j.plan_id AND c.created_at > j.joined_at
                          AND (r.plan_id IS NULL OR (c.created_at, c.id) > (r.last_read_at, r.last_read_message_id))
                          AND c.sender_id IS DISTINCT FROM ?
                          AND (c.metadata IS NULL OR c.metadata ->> 'refId' IS DISTINCT FROM ?::text
                               OR c.metadata ->> 'refType' <> 'MEMBER')   -- "<me> joined" is not news to me
                        LIMIT ?) capped) u
                WHERE u.n > 0""",
                ps -> {
                    ps.setArray(1, ps.getConnection().createArrayOf("text", planIds));
                    ps.setArray(2, ps.getConnection().createArrayOf("text", joinedAt));
                    ps.setObject(3, userId);
                    ps.setObject(4, userId);
                    ps.setString(5, userId.toString());
                    ps.setInt(6, UNREAD_CAP);
                },
                rs -> {
                    unread.put(rs.getObject("plan_id", UUID.class), rs.getInt("n"));
                });
        return unread;
    }
}
