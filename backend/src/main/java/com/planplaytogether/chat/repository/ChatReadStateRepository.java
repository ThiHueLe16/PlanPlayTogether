package com.planplaytogether.chat.repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code chat_read_states}: the newest message each member has read per plan; markers only move forward. */
@Repository
public class ChatReadStateRepository {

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
}
