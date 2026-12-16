package com.planplaytogether.expense.repository;

import com.planplaytogether.expense.domain.ConfirmedPayment;
import com.planplaytogether.expense.domain.DebtEdge;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * The balance aggregates (CLAUDE.md rule 11: one SQL aggregate per plan, never loading expenses). Debts come from
 * {@code expense_splits} (covering index {@code expense_splits_balance_idx}) joined to {@code expenses} only to skip
 * soft-deleted ones; only CONFIRMED settlements count.
 */
@Repository
public class BalanceRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public BalanceRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Per (debtor, payer): the debtor's shares of non-deleted expenses the payer paid, payer's own share excluded. */
    public List<DebtEdge> debtEdges(UUID planId) {
        return jdbc.query("""
                SELECT s.user_id AS debtor, s.paid_by AS creditor, sum(s.share_minor) AS amount
                FROM expense_splits s JOIN expenses e ON e.id = s.expense_id
                WHERE s.plan_id = :plan AND e.deleted_at IS NULL AND s.user_id <> s.paid_by
                GROUP BY s.user_id, s.paid_by""",
                Map.of("plan", planId),
                (rs, n) -> new DebtEdge(rs.getObject("debtor", UUID.class), rs.getObject("creditor", UUID.class),
                        rs.getLong("amount")));
    }

    public List<ConfirmedPayment> confirmedPayments(UUID planId) {
        return jdbc.query("""
                SELECT from_user, to_user, sum(amount_minor) AS amount FROM settlements
                WHERE plan_id = :plan AND status = 'CONFIRMED'
                GROUP BY from_user, to_user""",
                Map.of("plan", planId),
                (rs, n) -> new ConfirmedPayment(rs.getObject("from_user", UUID.class),
                        rs.getObject("to_user", UUID.class), rs.getLong("amount")));
    }

    /** The user's overall net per plan (+ owed to them), for several plans in one query; plans at 0 may be absent. */
    public Map<UUID, Long> netByPlan(UUID userId, Collection<UUID> planIds) {
        Map<UUID, Long> result = new HashMap<>();
        if (planIds.isEmpty()) {
            return result;
        }
        MapSqlParameterSource params = new MapSqlParameterSource("me", userId).addValue("plans", planIds);
        jdbc.query("""
                SELECT plan_id, sum(effect) AS net FROM (
                    SELECT s.plan_id, CASE WHEN s.paid_by = :me THEN s.share_minor ELSE -s.share_minor END AS effect
                    FROM expense_splits s JOIN expenses e ON e.id = s.expense_id
                    WHERE s.plan_id IN (:plans) AND e.deleted_at IS NULL AND s.user_id <> s.paid_by
                      AND (s.paid_by = :me OR s.user_id = :me)
                    UNION ALL
                    SELECT plan_id, CASE WHEN from_user = :me THEN amount_minor ELSE -amount_minor END
                    FROM settlements
                    WHERE plan_id IN (:plans) AND status = 'CONFIRMED' AND (from_user = :me OR to_user = :me)
                ) effects GROUP BY plan_id""",
                params,
                rs -> {
                    result.put(rs.getObject("plan_id", UUID.class), rs.getLong("net"));
                });
        return result;
    }

    /** Everything between me and other, newest first; the effects add up to my net with them. */
    public List<PairItemRow> pairItems(UUID planId, UUID me, UUID other) {
        MapSqlParameterSource params = new MapSqlParameterSource("plan", planId).addValue("me", me)
                .addValue("other", other);
        return jdbc.query("""
                SELECT 'EXPENSE' AS type, e.id, e.title, e.created_at AS at,
                       CASE WHEN e.paid_by = :me THEN s.share_minor ELSE -s.share_minor END AS effect
                FROM expenses e JOIN expense_splits s ON s.expense_id = e.id
                WHERE e.plan_id = :plan AND e.deleted_at IS NULL AND s.share_minor > 0
                  AND ((e.paid_by = :me AND s.user_id = :other) OR (e.paid_by = :other AND s.user_id = :me))
                UNION ALL
                SELECT 'SETTLEMENT', id, note, decided_at,
                       CASE WHEN from_user = :me THEN amount_minor ELSE -amount_minor END
                FROM settlements
                WHERE plan_id = :plan AND status = 'CONFIRMED'
                  AND ((from_user = :me AND to_user = :other) OR (from_user = :other AND to_user = :me))
                ORDER BY at DESC, id DESC""",
                params,
                (rs, n) -> new PairItemRow(rs.getString("type"), rs.getObject("id", UUID.class),
                        rs.getString("title"), rs.getTimestamp("at").toInstant(), rs.getLong("effect")));
    }

    public List<PendingSettlementRow> pendingSettlementsOf(UUID planId, UUID userId) {
        return jdbc.query("""
                SELECT id, from_user, to_user FROM settlements
                WHERE plan_id = :plan AND status = 'PENDING_CONFIRMATION' AND (from_user = :me OR to_user = :me)""",
                new MapSqlParameterSource("plan", planId).addValue("me", userId),
                (rs, n) -> new PendingSettlementRow(rs.getObject("id", UUID.class),
                        rs.getObject("from_user", UUID.class), rs.getObject("to_user", UUID.class)));
    }
}
