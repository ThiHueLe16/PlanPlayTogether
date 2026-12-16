package com.planplaytogether.expense.repository;

import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * Serialises settlement creation per pair ({@code pg_advisory_xact_lock}, released at commit): the second request
 * waits, then sees the first one's pending settlement and answers {@code 409 SETTLEMENT_ALREADY_PENDING} with its id.
 * Taken after the plan lock and before any settlement row is read.
 */
@Repository
public class SettlementPairLock {

    private final JdbcTemplate jdbc;

    public SettlementPairLock(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    public void lock(UUID planId, UUID a, UUID b) {
        String x = a.toString();
        String y = b.toString();
        String key = "settlement:" + planId + ":" + (x.compareTo(y) < 0 ? x + ":" + y : y + ":" + x);
        jdbc.queryForList("SELECT pg_advisory_xact_lock(hashtextextended(?, 0))", key);
    }
}
