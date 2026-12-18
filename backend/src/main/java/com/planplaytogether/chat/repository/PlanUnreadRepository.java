package com.planplaytogether.chat.repository;

import com.planplaytogether.plan.PlanUnread;
import java.time.Instant;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * The per-section unread counts of many plans in one query (no N+1):
 * <ul>
 *   <li>chat — TEXT/IMAGE messages after my read marker, not sent by me, and who joined/left (not my own join);
 *       the other SYSTEM lines belong to their sections;</li>
 *   <li>itinerary, expenses — distinct events / expenses and payments others changed after my seen marker.</li>
 * </ul>
 * All only after my (latest) join, each capped at {@link #UNREAD_CAP}. The cap limits the answer, not the scan:
 * {@code plan_activity} is kept {@code ppt.chat.activity-retention} (90 days), which bounds the work.
 */
@Repository
public class PlanUnreadRepository {

    /** Unread counts stop at this value; clients show "99+". */
    public static final int UNREAD_CAP = 100;

    private static final String SECTION = """
            SELECT count(*) AS n FROM (
                SELECT DISTINCT a.entity_id FROM plan_activity a
                WHERE a.plan_id = j.plan_id AND a.section = '%1$s' AND a.created_at > j.joined_at
                  AND a.actor_id <> ?
                  AND a.id > coalesce((SELECT s.last_seen_id FROM plan_section_reads s
                                       WHERE s.plan_id = j.plan_id AND s.user_id = ? AND s.section = '%1$s'), 0)
                LIMIT ?) capped""";

    private final JdbcTemplate jdbc;

    public PlanUnreadRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Plans with nothing unread are absent. */
    public Map<UUID, PlanUnread> unreadByPlan(UUID userId, Map<UUID, Instant> joinedAtByPlan) {
        Map<UUID, PlanUnread> unread = new HashMap<>();
        if (joinedAtByPlan.isEmpty()) {
            return unread;
        }
        String[] planIds = joinedAtByPlan.keySet().stream().map(UUID::toString).toArray(String[]::new);
        String[] joinedAt = joinedAtByPlan.keySet().stream()
                .map(id -> joinedAtByPlan.get(id).toString()).toArray(String[]::new);
        jdbc.query("""
                SELECT j.plan_id, c.n AS chat, i.n AS itinerary, e.n AS expenses
                FROM unnest(?::uuid[], ?::timestamptz[]) AS j(plan_id, joined_at)
                LEFT JOIN chat_read_states r ON r.plan_id = j.plan_id AND r.user_id = ?
                CROSS JOIN LATERAL (
                    SELECT count(*) AS n FROM (
                        SELECT 1 FROM chat_messages m
                        WHERE m.plan_id = j.plan_id AND m.created_at > j.joined_at
                          AND (m.type <> 'SYSTEM'   -- other SYSTEM lines count in their sections
                               OR (m.metadata ->> 'refType' = 'MEMBER' AND m.metadata ->> 'refId' IS DISTINCT FROM ?))
                          AND (r.plan_id IS NULL OR (m.created_at, m.id) > (r.last_read_at, r.last_read_message_id))
                          AND m.sender_id IS DISTINCT FROM ?
                        LIMIT ?) capped) c
                CROSS JOIN LATERAL (%s) i
                CROSS JOIN LATERAL (%s) e
                WHERE c.n + i.n + e.n > 0""".formatted(SECTION.formatted("ITINERARY"), SECTION.formatted("EXPENSES")),
                ps -> {
                    int p = 1;
                    ps.setArray(p++, ps.getConnection().createArrayOf("text", planIds));
                    ps.setArray(p++, ps.getConnection().createArrayOf("text", joinedAt));
                    ps.setObject(p++, userId);
                    ps.setString(p++, userId.toString());
                    ps.setObject(p++, userId);
                    ps.setInt(p++, UNREAD_CAP);
                    for (int section = 0; section < 2; section++) {
                        ps.setObject(p++, userId);
                        ps.setObject(p++, userId);
                        ps.setInt(p++, UNREAD_CAP);
                    }
                },
                rs -> {
                    unread.put(rs.getObject("plan_id", UUID.class),
                            new PlanUnread(rs.getInt("chat"), rs.getInt("itinerary"), rs.getInt("expenses")));
                });
        return unread;
    }
}
