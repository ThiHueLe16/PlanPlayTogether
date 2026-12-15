package com.planplaytogether.media.repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code media_upload_requests}: the append-only log behind the per-user upload rate limit. */
@Repository
public class MediaUploadRequestRepository {

    private final JdbcTemplate jdbc;

    public MediaUploadRequestRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Serialises the user's upload requests ({@code pg_advisory_xact_lock}, released at commit), so concurrent
     * requests cannot all pass the limit check at once.
     */
    public void lockOwner(UUID ownerId) {
        jdbc.queryForList("SELECT pg_advisory_xact_lock(hashtextextended(?, 0))", ownerId.toString());
    }

    public long countSince(UUID ownerId, Instant since) {
        Long count = jdbc.queryForObject(
                "SELECT count(*) FROM media_upload_requests WHERE owner_id = ? AND requested_at >= ?",
                Long.class, ownerId, Timestamp.from(since));
        return count == null ? 0 : count;
    }

    /** The {@code n}-th newest request (1 = newest) since {@code since}: when it leaves the window, one slot frees. */
    public Optional<Instant> nthNewestSince(UUID ownerId, Instant since, int n) {
        return jdbc.query("""
                SELECT requested_at FROM media_upload_requests WHERE owner_id = ? AND requested_at >= ?
                ORDER BY requested_at DESC OFFSET ? LIMIT 1""",
                (rs, i) -> rs.getTimestamp(1).toInstant(), ownerId, Timestamp.from(since), n - 1)
                .stream().findFirst();
    }

    public void record(UUID ownerId, Instant at) {
        jdbc.update("INSERT INTO media_upload_requests (owner_id, requested_at) VALUES (?, ?)",
                ownerId, Timestamp.from(at));
    }

    public int deleteBefore(Instant cutoff) {
        return jdbc.update("DELETE FROM media_upload_requests WHERE requested_at < ?", Timestamp.from(cutoff));
    }
}
