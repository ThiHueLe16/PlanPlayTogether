package com.planplaytogether.expense.repository;

import com.planplaytogether.expense.domain.SplitShare;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * {@code expense_splits}: one row per participant, replaced as a whole when the split changes. Rows of soft-deleted
 * expenses stay (the balance aggregates join {@code expenses} to skip them).
 */
@Repository
public class ExpenseSplitRepository {

    private final JdbcTemplate jdbc;

    public ExpenseSplitRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** The expense row must be flushed first (composite FK to {@code expenses (id, plan_id, paid_by)}). */
    public void replace(UUID expenseId, UUID planId, UUID paidBy, List<SplitShare> shares) {
        jdbc.update("DELETE FROM expense_splits WHERE expense_id = ?", expenseId);
        if (shares.isEmpty()) {
            return;
        }
        // One statement for all rows: parallel arrays unnested together.
        jdbc.update("""
                INSERT INTO expense_splits (expense_id, user_id, plan_id, paid_by, share_minor, shares_weight)
                SELECT ?, u, ?, ?, s, w FROM unnest(?::uuid[], ?::bigint[], ?::int[]) AS t (u, s, w)""", ps -> {
            ps.setObject(1, expenseId);
            ps.setObject(2, planId);
            ps.setObject(3, paidBy);
            ps.setArray(4, ps.getConnection().createArrayOf("uuid",
                    shares.stream().map(SplitShare::userId).toArray()));
            ps.setArray(5, ps.getConnection().createArrayOf("bigint",
                    shares.stream().map(SplitShare::shareMinor).toArray()));
            ps.setArray(6, ps.getConnection().createArrayOf("int",
                    shares.stream().map(SplitShare::sharesWeight).toArray()));
        });
    }

    /** Split rows per expense, participants in canonical user-id order (lower-case UUID text). */
    public Map<UUID, List<SplitRow>> findByExpenses(Collection<UUID> expenseIds) {
        Map<UUID, List<SplitRow>> result = new HashMap<>();
        if (expenseIds.isEmpty()) {
            return result;
        }
        jdbc.query("""
                SELECT expense_id, user_id, share_minor, shares_weight FROM expense_splits
                WHERE expense_id = ANY (?) ORDER BY expense_id, user_id::text""",
                ps -> ps.setArray(1, ps.getConnection().createArrayOf("uuid", expenseIds.toArray())),
                rs -> {
                    UUID expenseId = rs.getObject("expense_id", UUID.class);
                    result.computeIfAbsent(expenseId, id -> new ArrayList<>()).add(new SplitRow(expenseId,
                            rs.getObject("user_id", UUID.class), rs.getLong("share_minor"),
                            (Integer) rs.getObject("shares_weight")));
                });
        return result;
    }

    public Map<UUID, SplitStats> statsFor(Collection<UUID> expenseIds, UUID me) {
        Map<UUID, SplitStats> result = new HashMap<>();
        if (expenseIds.isEmpty()) {
            return result;
        }
        jdbc.query("""
                SELECT expense_id, count(*) AS n, max(share_minor) FILTER (WHERE user_id = ?) AS mine
                FROM expense_splits WHERE expense_id = ANY (?) GROUP BY expense_id""",
                ps -> {
                    ps.setObject(1, me);
                    ps.setArray(2, ps.getConnection().createArrayOf("uuid", expenseIds.toArray()));
                },
                rs -> {
                    result.put(rs.getObject("expense_id", UUID.class),
                            new SplitStats(rs.getInt("n"), (Long) rs.getObject("mine")));
                });
        return result;
    }
}
