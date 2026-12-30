package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.domain.PlanListSort;
import com.planplaytogether.plan.domain.PlanStatusFilter;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.MapSqlParameterSource;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * "My plans" ordered and filtered by their dates (contract §6, {@code GET /plans?sort=&status=}), keyset-paged.
 * Each sort becomes the ascending tuple {@code (grp, k1, k2, id)}, dates as day numbers (negated for "latest
 * first"), so one row comparison continues after the cursor. The SQL fragments are constants chosen by enum, never
 * built from input. A user has few plans, so no extra index: the membership lookup is the selective part.
 */
@Repository
public class PlanDateListRepository {

    private static final String START = "(p.start_date - DATE '1970-01-01')";
    private static final String END = "(p.end_date - DATE '1970-01-01')";
    private static final String CURRENT = "p.end_date >= :today";

    private final NamedParameterJdbcTemplate jdbc;

    public PlanDateListRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** Up to {@code limit} rows after {@code after} ({@code null} = from the start). */
    public List<PlanDateRow> page(UUID userId, PlanListSort sort, PlanStatusFilter status, LocalDate today,
            PlanListKey after, int limit) {
        String[] keys = switch (sort) {
            case SMART -> new String[] {
                "CASE WHEN " + CURRENT + " THEN 0 ELSE 1 END",
                "CASE WHEN " + CURRENT + " THEN " + START + " ELSE -" + END + " END",
                "CASE WHEN " + CURRENT + " THEN " + END + " ELSE -" + START + " END"};
            case OLDEST_FIRST -> new String[] {"0", START, END};
            case NEWEST_FIRST -> new String[] {"0", "-" + START, "-" + END};
        };
        String filter = switch (status) {
            case ALL -> "";
            case ONGOING -> " AND p.start_date <= :today AND p.end_date >= :today";
            case UPCOMING -> " AND p.start_date > :today";
            case PAST -> " AND p.end_date < :today";
        };
        String sql = """
                SELECT * FROM (
                    SELECT p.id, p.title, p.destination, p.start_date, p.end_date, p.currency, p.cover_media_id,
                           m.joined_at, %s AS grp, %s AS k1, %s AS k2
                    FROM plan_members m JOIN plans p ON p.id = m.plan_id
                    WHERE m.user_id = :user AND m.status = 'ACTIVE' AND p.deleted_at IS NULL%s
                ) mine
                %s
                ORDER BY grp, k1, k2, id
                LIMIT :limit""".formatted(keys[0], keys[1], keys[2], filter,
                after == null ? "" : "WHERE (grp, k1, k2, id) > (:afterGroup, :afterKey1, :afterKey2, :afterId)");
        MapSqlParameterSource params = new MapSqlParameterSource("user", userId)
                .addValue("today", today)
                .addValue("limit", limit);
        if (after != null) {
            params.addValue("afterGroup", after.group()).addValue("afterKey1", after.key1())
                    .addValue("afterKey2", after.key2()).addValue("afterId", after.id());
        }
        return jdbc.query(sql, params, (rs, n) -> {
            UUID id = rs.getObject("id", UUID.class);
            PlanCardRow card = new PlanCardRow(id, rs.getString("title"), rs.getString("destination"),
                    rs.getObject("start_date", LocalDate.class), rs.getObject("end_date", LocalDate.class),
                    rs.getString("currency"), rs.getObject("cover_media_id", UUID.class),
                    rs.getTimestamp("joined_at").toInstant());
            return new PlanDateRow(card, new PlanListKey(rs.getInt("grp"), rs.getLong("k1"), rs.getLong("k2"), id));
        });
    }
}
