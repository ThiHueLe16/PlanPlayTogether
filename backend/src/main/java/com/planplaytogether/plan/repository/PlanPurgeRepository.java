package com.planplaytogether.plan.repository;

import java.sql.Timestamp;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

/**
 * Hard deletion of plans past their restore window, and their tombstones. Plain SQL: the purge must not go through
 * the persistence context, and it relies on PostgreSQL features ({@code SKIP LOCKED}, {@code SET CONSTRAINTS}).
 * Every method must run inside the caller's transaction (enforced: {@code SET CONSTRAINTS} outside one does nothing).
 */
@Repository
@Transactional(propagation = Propagation.MANDATORY)
public class PlanPurgeRepository {

    private final JdbcTemplate jdbc;

    public PlanPurgeRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Locks the plan whose restore window ended first. {@code SKIP LOCKED} lets several instances purge in parallel
     * without picking the same plan, and skips a plan a user is restoring right now (restore holds its row lock).
     * {@code skip}: plans that already failed in this run.
     */
    public Optional<DuePlan> lockNextDue(Instant now, Collection<UUID> skip) {
        List<DuePlan> rows = jdbc.query("""
                SELECT id, deleted_by FROM plans
                WHERE deleted_at IS NOT NULL AND purge_after <= ? AND id <> ALL (?)
                ORDER BY purge_after
                LIMIT 1
                FOR UPDATE SKIP LOCKED""",
                ps -> {
                    ps.setTimestamp(1, Timestamp.from(now));
                    ps.setArray(2, ps.getConnection().createArrayOf("uuid", skip.toArray()));
                },
                (rs, n) -> new DuePlan(rs.getObject("id", UUID.class), rs.getObject("deleted_by", UUID.class)));
        return rows.stream().findFirst();
    }

    /**
     * Writes the tombstone and deletes the plan; every child table follows by {@code ON DELETE CASCADE}. The
     * membership and plan-currency FKs are {@code DEFERRABLE}: deferring them lets the cascade remove plan_members,
     * expenses and settlements in any order and checks them once at commit (when all are gone).
     */
    public void hardDelete(DuePlan plan, Instant now) {
        jdbc.execute("SET CONSTRAINTS ALL DEFERRED");
        jdbc.execute("SET LOCAL lock_timeout = '5s'");   // a long transaction on a child row fails this plan, not the job
        jdbc.update("""
                INSERT INTO plan_tombstones (plan_id, deleted_by, purged_at) VALUES (?, ?, ?)
                ON CONFLICT (plan_id) DO NOTHING""", plan.id(), plan.deletedBy(), Timestamp.from(now));
        jdbc.update("DELETE FROM plans WHERE id = ?", plan.id());
        // Check the deferred FKs now, inside the caller's code, instead of at commit: a violation (e.g. another plan
        // still referencing one of this plan's media objects) then fails this plan only, with a catchable error.
        jdbc.execute("SET CONSTRAINTS ALL IMMEDIATE");
    }

    /** The plan's guests (also removed ones), before the purge cascades their memberships away. */
    public List<UUID> guestIds(UUID planId) {
        return jdbc.queryForList("SELECT user_id FROM plan_members WHERE plan_id = ? AND added_by IS NOT NULL",
                UUID.class, planId);
    }

    public int deleteTombstonesPurgedBefore(Instant cutoff) {
        return jdbc.update("DELETE FROM plan_tombstones WHERE purged_at < ?", Timestamp.from(cutoff));
    }

    public boolean isPurgedFor(UUID planId, UUID deletedBy) {
        return Boolean.TRUE.equals(jdbc.queryForObject(
                "SELECT EXISTS (SELECT 1 FROM plan_tombstones WHERE plan_id = ? AND deleted_by = ?)",
                Boolean.class, planId, deletedBy));
    }
}
