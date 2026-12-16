package com.planplaytogether.chat.repository;

import com.planplaytogether.chat.domain.ChatMessageType;
import com.planplaytogether.chat.domain.ChatRefType;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Instant;
import java.time.OffsetDateTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.jdbc.core.RowMapper;
import org.springframework.stereotype.Repository;

/**
 * {@code chat_messages} via plain SQL: inserts use {@code ON CONFLICT DO NOTHING} so a resent {@code clientMsgId}
 * or a redelivered domain event never aborts the transaction. Pages are keyset, newest first
 * ({@code chat_messages_plan_keyset_idx}).
 */
@Repository
public class ChatMessageRepository {

    private static final String COLUMNS = """
            SELECT id, plan_id, client_msg_id, type, sender_id, body, media_id,
                   metadata ->> 'refType' AS ref_type, metadata ->> 'refId' AS ref_id, created_at
            FROM chat_messages
            """;
    private static final RowMapper<ChatMessageRow> ROW = ChatMessageRepository::row;

    private final JdbcTemplate jdbc;

    public ChatMessageRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Serialises requests with the same sender and {@code clientMsgId} until commit: a concurrent resend waits, then
     * finds the first one's message instead of failing on its already-attached image.
     */
    public void lockClientMessage(UUID senderId, UUID clientMsgId) {
        jdbc.queryForList("SELECT pg_advisory_xact_lock(hashtextextended(?, 0))",
                "chat:" + senderId + ":" + clientMsgId);
    }

    /** Savepoints in the surrounding transaction: an expected failure can be undone without aborting it. */
    public void savepoint(String name) {
        jdbc.execute("SAVEPOINT " + name);
    }

    public void rollbackTo(String name) {
        jdbc.execute("ROLLBACK TO SAVEPOINT " + name);
    }

    public void release(String name) {
        jdbc.execute("RELEASE SAVEPOINT " + name);
    }

    /** False if this sender already used {@code clientMsgId} (possibly in a transaction that just committed). */
    public boolean insertMemberMessage(UUID id, UUID planId, UUID senderId, ChatMessageType type, String body,
            UUID mediaId, UUID clientMsgId, Instant createdAt) {
        return jdbc.update("""
                INSERT INTO chat_messages (id, plan_id, sender_id, type, body, media_id, client_msg_id, created_at)
                VALUES (?, ?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT ON CONSTRAINT chat_messages_client_msg_unique DO NOTHING""",
                id, planId, senderId, type.name(), body, mediaId, clientMsgId, Timestamp.from(createdAt)) == 1;
    }

    /** False if a message for {@code sourceEventId} exists already (event redelivered). */
    public boolean insertSystemMessage(UUID id, UUID planId, String body, ChatRefType refType, UUID refId,
            UUID sourceEventId, Instant createdAt) {
        return jdbc.update("""
                INSERT INTO chat_messages (id, plan_id, type, body, metadata, source_event_id, created_at)
                VALUES (?, ?, 'SYSTEM', ?, jsonb_build_object('refType', ?::text, 'refId', ?::text), ?, ?)
                ON CONFLICT (source_event_id) DO NOTHING""",
                id, planId, body, refType.name(), refId.toString(), sourceEventId, Timestamp.from(createdAt)) == 1;
    }

    public Optional<ClientMessageRef> findByClientMsgId(UUID senderId, UUID clientMsgId) {
        return jdbc.query("SELECT id, plan_id FROM chat_messages WHERE sender_id = ? AND client_msg_id = ?",
                (rs, n) -> new ClientMessageRef(rs.getObject("id", UUID.class), rs.getObject("plan_id", UUID.class)),
                senderId, clientMsgId).stream().findFirst();
    }

    public Optional<ChatMessageRow> findRow(UUID id) {
        return jdbc.query(COLUMNS + "WHERE id = ?", ROW, id).stream().findFirst();
    }

    /** The message's {@code created_at} if it belongs to the plan. */
    public Optional<Instant> findCreatedAt(UUID planId, UUID messageId) {
        return jdbc.query("SELECT created_at FROM chat_messages WHERE id = ? AND plan_id = ?",
                (rs, n) -> rs.getObject("created_at", OffsetDateTime.class).toInstant(), messageId, planId)
                .stream().findFirst();
    }

    public List<ChatMessageRow> findFirstPage(UUID planId, int limit) {
        return jdbc.query(COLUMNS + "WHERE plan_id = ? ORDER BY created_at DESC, id DESC LIMIT ?", ROW, planId,
                limit);
    }

    public List<ChatMessageRow> findPageAfter(UUID planId, Instant afterAt, UUID afterId, int limit) {
        return jdbc.query(COLUMNS + """
                WHERE plan_id = ? AND (created_at, id) < (?, ?)
                ORDER BY created_at DESC, id DESC LIMIT ?""", ROW, planId, Timestamp.from(afterAt), afterId, limit);
    }

    private static ChatMessageRow row(ResultSet rs, int rowNum) throws SQLException {
        String refType = rs.getString("ref_type");
        String refId = rs.getString("ref_id");
        return new ChatMessageRow(rs.getObject("id", UUID.class), rs.getObject("plan_id", UUID.class),
                rs.getObject("client_msg_id", UUID.class), ChatMessageType.valueOf(rs.getString("type")),
                rs.getObject("sender_id", UUID.class), rs.getString("body"), rs.getObject("media_id", UUID.class),
                refType == null ? null : ChatRefType.valueOf(refType), refId == null ? null : UUID.fromString(refId),
                rs.getObject("created_at", OffsetDateTime.class).toInstant());
    }
}
