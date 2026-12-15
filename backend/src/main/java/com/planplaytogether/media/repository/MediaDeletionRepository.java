package com.planplaytogether.media.repository;

import java.util.Collection;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * Removing media objects: their keys go to the {@code media_deletions} outbox in the same statement that removes the
 * rows (or before the plan cascade removes them), and {@code MediaCleanupJob} deletes the S3 objects later.
 */
@Repository
public class MediaDeletionRepository {

    private final JdbcTemplate jdbc;

    public MediaDeletionRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Deletes the rows and queues their keys; @return how many rows were removed. */
    public int release(Collection<UUID> mediaIds) {
        if (mediaIds.isEmpty()) {
            return 0;
        }
        return jdbc.update(con -> {
            var ps = con.prepareStatement("""
                    WITH gone AS (DELETE FROM media_objects WHERE id = ANY (?) RETURNING object_key)
                    INSERT INTO media_deletions (object_key) SELECT object_key FROM gone ON CONFLICT DO NOTHING""");
            ps.setArray(1, con.createArrayOf("uuid", mediaIds.toArray()));
            return ps;
        });
    }

    /**
     * Like {@link #release} but only for rows still unattached: a row attached concurrently is locked by that
     * transaction, and after it commits this statement re-checks the row and leaves it alone.
     */
    public int releaseIfUnattached(Collection<UUID> mediaIds) {
        if (mediaIds.isEmpty()) {
            return 0;
        }
        return jdbc.update(con -> {
            var ps = con.prepareStatement("""
                    WITH gone AS (DELETE FROM media_objects WHERE id = ANY (?) AND attached_at IS NULL
                                  RETURNING object_key)
                    INSERT INTO media_deletions (object_key) SELECT object_key FROM gone ON CONFLICT DO NOTHING""");
            ps.setArray(1, con.createArrayOf("uuid", mediaIds.toArray()));
            return ps;
        });
    }

    /** Queues the keys of every media object of the plan (the rows are deleted by the plan's cascade). */
    public int queuePlan(UUID planId) {
        return jdbc.update("""
                INSERT INTO media_deletions (object_key)
                SELECT object_key FROM media_objects WHERE plan_id = ? ON CONFLICT DO NOTHING""", planId);
    }

    /** Queues one key (e.g. the upload key of a completed upload, whose bytes were copied to the final key). */
    public void queue(String objectKey) {
        jdbc.update("INSERT INTO media_deletions (object_key) VALUES (?) ON CONFLICT DO NOTHING", objectKey);
    }

    /**
     * The next keys to delete, fewest attempts first (keys S3 keeps refusing sink to the back), locked for this
     * transaction ({@code SKIP LOCKED}: concurrent runs take others).
     */
    public List<String> lockBatch(int limit) {
        return jdbc.queryForList("""
                SELECT object_key FROM media_deletions ORDER BY attempts, queued_at LIMIT ? FOR UPDATE SKIP LOCKED""",
                String.class, limit);
    }

    public void delete(Collection<String> objectKeys) {
        if (!objectKeys.isEmpty()) {
            jdbc.update(con -> {
                var ps = con.prepareStatement("DELETE FROM media_deletions WHERE object_key = ANY (?)");
                ps.setArray(1, con.createArrayOf("varchar", objectKeys.toArray()));
                return ps;
            });
        }
    }

    public void countAttempt(Collection<String> objectKeys) {
        if (!objectKeys.isEmpty()) {
            jdbc.update(con -> {
                var ps = con.prepareStatement(
                        "UPDATE media_deletions SET attempts = attempts + 1 WHERE object_key = ANY (?)");
                ps.setArray(1, con.createArrayOf("varchar", objectKeys.toArray()));
                return ps;
            });
        }
    }
}
