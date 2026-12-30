package com.planplaytogether.chat.repository;

import com.planplaytogether.chat.domain.PlanSection;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * {@code plan_activity} and {@code plan_section_reads}: what changed per section, and how far each member has seen.
 * A redelivered domain event (after a restart) may add a second row for the same change: while the first is unseen,
 * unread counts distinct entities so it doesn't show; after it was seen, the replay shows as new once. Accepted —
 * it only costs a badge.
 */
@Repository
public class PlanActivityRepository {

    private final JdbcTemplate jdbc;

    public PlanActivityRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public void record(UUID planId, PlanSection section, UUID entityId, UUID actorId, Instant at) {
        jdbc.update("""
                INSERT INTO plan_activity (plan_id, section, entity_id, actor_id, created_at)
                VALUES (?, ?, ?, ?, ?)""", planId, section.name(), entityId, actorId, Timestamp.from(at));
    }

    /** Deletes changes recorded before {@code cutoff}; returns how many. */
    public int deleteBefore(Instant cutoff) {
        return jdbc.update("DELETE FROM plan_activity WHERE created_at < ?", Timestamp.from(cutoff));
    }

    /**
     * Everything recorded in the section so far counts as seen; the marker never moves back. A change committed in
     * the same instant with a smaller id can be passed over — it is still shown on screen, only its badge is lost.
     */
    public void markSeen(UUID planId, UUID userId, PlanSection section) {
        jdbc.update("""
                INSERT INTO plan_section_reads (plan_id, user_id, section, last_seen_id)
                SELECT ?, ?, ?, coalesce(max(a.id), 0)
                FROM plan_activity a WHERE a.plan_id = ? AND a.section = ?
                ON CONFLICT (plan_id, user_id, section) DO UPDATE
                    SET last_seen_id = EXCLUDED.last_seen_id
                    WHERE plan_section_reads.last_seen_id < EXCLUDED.last_seen_id""",
                planId, userId, section.name(), planId, section.name());
    }
}
