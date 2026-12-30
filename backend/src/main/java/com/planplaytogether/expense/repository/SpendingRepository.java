package com.planplaytogether.expense.repository;

import com.planplaytogether.expense.domain.PersonTotals;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * "Who paid what" sums for one plan in one SQL aggregate (CLAUDE.md rule 11), from the stored, converted amounts
 * only: shares and payers of non-deleted expenses, and CONFIRMED settlements in both directions.
 */
@Repository
public class SpendingRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public SpendingRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** One row per person with any share, payment or confirmed settlement in the plan. */
    public List<PersonTotals> totalsOf(UUID planId) {
        return jdbc.query("""
                SELECT person, sum(share) AS share, sum(paid) AS paid, sum(sent) AS sent, sum(received) AS received
                FROM (
                    SELECT s.user_id AS person, s.share_minor AS share, 0::bigint AS paid, 0::bigint AS sent,
                           0::bigint AS received
                    FROM expense_splits s JOIN expenses e ON e.id = s.expense_id
                    WHERE s.plan_id = :plan AND e.deleted_at IS NULL
                    UNION ALL
                    SELECT paid_by, 0, amount_minor, 0, 0
                    FROM expenses WHERE plan_id = :plan AND deleted_at IS NULL
                    UNION ALL
                    SELECT from_user, 0, 0, amount_minor, 0
                    FROM settlements WHERE plan_id = :plan AND status = 'CONFIRMED'
                    UNION ALL
                    SELECT to_user, 0, 0, 0, amount_minor
                    FROM settlements WHERE plan_id = :plan AND status = 'CONFIRMED'
                ) sums
                GROUP BY person""",
                Map.of("plan", planId),
                (rs, n) -> new PersonTotals(rs.getObject("person", UUID.class), rs.getLong("share"),
                        rs.getLong("paid"), rs.getLong("sent"), rs.getLong("received")));
    }
}
