package com.planplaytogether.itinerary.repository;

import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * {@code event_photos}. Photos are added once the media module ships (READY uploads); until then this only counts
 * and removes rows.
 */
@Repository
public class EventPhotoRepository {

    private final JdbcTemplate jdbc;

    public EventPhotoRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public Map<UUID, Long> countByEvents(Collection<UUID> eventIds) {
        Map<UUID, Long> result = new HashMap<>();
        if (eventIds.isEmpty()) {
            return result;
        }
        jdbc.query("SELECT event_id, count(*) AS n FROM event_photos WHERE event_id = ANY (?) GROUP BY event_id",
                ps -> ps.setArray(1, ps.getConnection().createArrayOf("uuid", eventIds.toArray())),
                rs -> {
                    result.put(rs.getObject("event_id", UUID.class), rs.getLong("n"));
                });
        return result;
    }

    /** Photos of the plan's non-deleted events (deletion preview). */
    public long countInPlan(UUID planId) {
        Long count = jdbc.queryForObject("""
                SELECT count(*) FROM event_photos p JOIN itinerary_events e ON e.id = p.event_id
                WHERE e.plan_id = ? AND e.deleted_at IS NULL""", Long.class, planId);
        return count == null ? 0 : count;
    }

    /** Deletes the event's photo rows; @return their media ids (the media objects are removed by the media module). */
    public List<UUID> deleteForEvent(UUID eventId) {
        return jdbc.queryForList("DELETE FROM event_photos WHERE event_id = ? RETURNING media_id", UUID.class, eventId);
    }
}
