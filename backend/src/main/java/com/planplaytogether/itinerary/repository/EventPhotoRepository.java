package com.planplaytogether.itinerary.repository;

import java.util.Collection;
import java.util.HashMap;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code event_photos}: which media objects (EVENT_PHOTO uploads, attached through the media module) an event shows. */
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

    public void insert(UUID id, UUID eventId, UUID mediaId, UUID uploadedBy, Instant createdAt) {
        jdbc.update("INSERT INTO event_photos (id, event_id, media_id, uploaded_by, created_at) VALUES (?, ?, ?, ?, ?)",
                id, eventId, mediaId, uploadedBy, Timestamp.from(createdAt));
    }

    /** The event's photos, oldest first. */
    public List<EventPhotoRow> findByEvent(UUID eventId) {
        return jdbc.query("""
                SELECT id, media_id, uploaded_by, created_at FROM event_photos WHERE event_id = ?
                ORDER BY created_at, id""",
                (rs, n) -> new EventPhotoRow(rs.getObject("id", UUID.class), rs.getObject("media_id", UUID.class),
                        rs.getObject("uploaded_by", UUID.class), rs.getTimestamp("created_at").toInstant()),
                eventId);
    }

    public long countByEvent(UUID eventId) {
        Long count = jdbc.queryForObject("SELECT count(*) FROM event_photos WHERE event_id = ?", Long.class, eventId);
        return count == null ? 0 : count;
    }

    public Optional<EventPhotoRow> find(UUID eventId, UUID photoId) {
        return jdbc.query("SELECT id, media_id, uploaded_by, created_at FROM event_photos WHERE id = ? AND event_id = ?",
                (rs, n) -> new EventPhotoRow(rs.getObject("id", UUID.class), rs.getObject("media_id", UUID.class),
                        rs.getObject("uploaded_by", UUID.class), rs.getTimestamp("created_at").toInstant()),
                photoId, eventId).stream().findFirst();
    }

    /** Deletes one photo row of the event; @return its media id and uploader, empty if there is no such photo. */
    public Optional<EventPhotoRow> delete(UUID eventId, UUID photoId) {
        return jdbc.query("""
                DELETE FROM event_photos WHERE id = ? AND event_id = ?
                RETURNING id, media_id, uploaded_by, created_at""",
                (rs, n) -> new EventPhotoRow(rs.getObject("id", UUID.class), rs.getObject("media_id", UUID.class),
                        rs.getObject("uploaded_by", UUID.class), rs.getTimestamp("created_at").toInstant()),
                photoId, eventId).stream().findFirst();
    }

    /** Deletes the event's photo rows; @return their media ids (the caller releases them in the media module). */
    public List<UUID> deleteForEvent(UUID eventId) {
        return jdbc.queryForList("DELETE FROM event_photos WHERE event_id = ? RETURNING media_id", UUID.class, eventId);
    }
}
