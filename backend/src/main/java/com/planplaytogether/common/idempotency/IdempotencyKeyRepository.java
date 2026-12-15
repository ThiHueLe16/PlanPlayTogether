package com.planplaytogether.common.idempotency;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.dao.DataAccessException;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code idempotency_keys} (PK user_id, idempotency_key). The claim is an {@code INSERT … ON CONFLICT DO NOTHING}: a
 * concurrent request with the same key waits on the first one's uncommitted row (bounded by {@code lock_timeout}) and
 * then sees it committed — or gone, if the first request failed and rolled back.
 */
@Repository
@Transactional(propagation = Propagation.MANDATORY)
public class IdempotencyKeyRepository {

    /**
     * How long a duplicate waits for the first request before {@code 409 REQUEST_IN_PROGRESS}. Must stay below the
     * pool's {@code statement_timeout} (5 s, application.yml), which would otherwise cancel the wait first.
     */
    static final Duration WAIT_FOR_FIRST = Duration.ofSeconds(3);

    private final JdbcTemplate jdbc;

    public IdempotencyKeyRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * @return empty if this request claimed the key (the caller runs it), or the stored answer to replay.
     * @throws DomainException {@code 422 IDEMPOTENCY_KEY_REUSED} for the same key with another request
     */
    public Optional<StoredResponse> claim(UUID userId, String key, String requestHash, Instant expiredBefore) {
        jdbc.execute("SET LOCAL lock_timeout = '" + WAIT_FOR_FIRST.toMillis() + "ms'");
        jdbc.update("DELETE FROM idempotency_keys WHERE user_id = ? AND idempotency_key = ? AND created_at < ?",
                userId, key, Timestamp.from(expiredBefore));
        int inserted;
        try {
            inserted = jdbc.update("""
                    INSERT INTO idempotency_keys (user_id, idempotency_key, request_hash, status)
                    VALUES (?, ?, ?, 'IN_PROGRESS') ON CONFLICT DO NOTHING""", userId, key, requestHash);
        } catch (DataAccessException ex) {
            if (gaveUpWaiting(ex)) {
                throw inProgress();   // the transaction is aborted now; the caller rolls it back
            }
            throw ex;
        }
        jdbc.execute("SET LOCAL lock_timeout TO DEFAULT");
        if (inserted == 1) {
            return Optional.empty();
        }
        List<StoredRow> rows = jdbc.query("""
                SELECT request_hash, status, response_status, response_body::text AS body
                FROM idempotency_keys WHERE user_id = ? AND idempotency_key = ?""",
                (rs, n) -> new StoredRow(rs.getString("request_hash"), rs.getString("status"),
                        rs.getInt("response_status"), rs.getString("body")),
                userId, key);
        if (rows.isEmpty()) {
            // The first request rolled back after our insert had already given up: treat like "still running".
            throw inProgress();
        }
        StoredRow row = rows.getFirst();
        if (!row.requestHash().equals(requestHash)) {
            throw new DomainException(ErrorCode.IDEMPOTENCY_KEY_REUSED,
                    "This Idempotency-Key was already used for a different request.");
        }
        if (!"DONE".equals(row.status())) {
            throw inProgress();
        }
        return Optional.of(new StoredResponse(row.responseStatus(), row.body()));
    }

    public void complete(UUID userId, String key, int status, String jsonBody) {
        jdbc.update("""
                UPDATE idempotency_keys
                SET status = 'DONE', response_status = ?, response_body = CAST(? AS jsonb), completed_at = now()
                WHERE user_id = ? AND idempotency_key = ?""", status, jsonBody, userId, key);
    }

    public int deleteCreatedBefore(Instant cutoff) {
        return jdbc.update("DELETE FROM idempotency_keys WHERE created_at < ?", Timestamp.from(cutoff));
    }

    /**
     * {@code lock_timeout} (55P03) or {@code statement_timeout} (57014). Matched by SQLState: Spring leaves 55P03
     * uncategorized, so exception types alone are not enough.
     */
    private static boolean gaveUpWaiting(DataAccessException ex) {
        for (Throwable cause = ex; cause != null; cause = cause.getCause()) {
            if (cause instanceof SQLException sql
                    && ("55P03".equals(sql.getSQLState()) || "57014".equals(sql.getSQLState()))) {
                return true;
            }
        }
        return false;
    }

    static DomainException inProgress() {
        return new DomainException(ErrorCode.REQUEST_IN_PROGRESS,
                "The same request is still being processed. Retry in a moment.");
    }

    private record StoredRow(String requestHash, String status, int responseStatus, String body) {
    }
}
