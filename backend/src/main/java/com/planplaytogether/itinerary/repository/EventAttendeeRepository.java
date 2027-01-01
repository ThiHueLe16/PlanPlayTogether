package com.planplaytogether.itinerary.repository;

import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * {@code event_attendees} (PK event_id, user_id): a plain set per event, so plain SQL. Callers hold the event's row
 * lock while changing it. Rows of members who left stay (shown as former members, not counted).
 */
@Repository
public class EventAttendeeRepository {

    private final JdbcTemplate jdbc;

    public EventAttendeeRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Listed user ids per event, in user-id order; events without rows are absent. */
    public Map<UUID, List<UUID>> findByEvents(Collection<UUID> eventIds) {
        Map<UUID, List<UUID>> result = new HashMap<>();
        if (eventIds.isEmpty()) {
            return result;
        }
        jdbc.query("SELECT event_id, user_id FROM event_attendees WHERE event_id = ANY (?) ORDER BY event_id, user_id::text",
                ps -> ps.setArray(1, ps.getConnection().createArrayOf("uuid", eventIds.toArray())),
                rs -> {
                    result.computeIfAbsent(rs.getObject("event_id", UUID.class), id -> new ArrayList<>())
                            .add(rs.getObject("user_id", UUID.class));
                });
        return result;
    }

    public void replace(UUID eventId, Collection<UUID> userIds) {
        jdbc.update("DELETE FROM event_attendees WHERE event_id = ?", eventId);
        userIds.forEach(userId -> add(eventId, userId));
    }

    /** @return whether the user was not listed before */
    public boolean add(UUID eventId, UUID userId) {
        return jdbc.update("INSERT INTO event_attendees (event_id, user_id) VALUES (?, ?) ON CONFLICT DO NOTHING",
                eventId, userId) == 1;
    }

    /**
     * Drops the user from every event of the plan (a removed guest). The caller holds the plan's {@code FOR UPDATE}
     * lock, which keeps every event write of the plan out meanwhile.
     */
    public void removeFromPlan(UUID planId, UUID userId) {
        jdbc.update("""
                DELETE FROM event_attendees a USING itinerary_events e
                WHERE a.event_id = e.id AND e.plan_id = ? AND a.user_id = ?""", planId, userId);
    }

    /** @return whether the user was listed */
    public boolean remove(UUID eventId, UUID userId) {
        return jdbc.update("DELETE FROM event_attendees WHERE event_id = ? AND user_id = ?", eventId, userId) == 1;
    }
}
