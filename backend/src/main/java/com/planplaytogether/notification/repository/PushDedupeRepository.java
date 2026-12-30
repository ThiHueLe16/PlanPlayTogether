package com.planplaytogether.notification.repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code push_dedupe}: notifications already queued, so a replayed event queues nothing twice. */
@Repository
public class PushDedupeRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public PushDedupeRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** {@code true} the first time a key is seen. */
    public boolean firstTime(UUID key, Instant now) {
        return jdbc.update("INSERT INTO push_dedupe (key, created_at) VALUES (:key, :now) ON CONFLICT DO NOTHING",
                Map.of("key", key, "now", Timestamp.from(now))) == 1;
    }

    public int deleteBefore(Instant cutoff) {
        return jdbc.update("DELETE FROM push_dedupe WHERE created_at < :cutoff",
                Map.of("cutoff", Timestamp.from(cutoff)));
    }
}
