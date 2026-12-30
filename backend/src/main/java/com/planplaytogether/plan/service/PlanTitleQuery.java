package com.planplaytogether.plan.service;

import com.planplaytogether.plan.PlanTitles;
import java.util.Collection;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Service;

/** {@link PlanTitles} straight from {@code plans}, soft-deleted rows included. */
@Service
public class PlanTitleQuery implements PlanTitles {

    private final NamedParameterJdbcTemplate jdbc;

    public PlanTitleQuery(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    @Override
    public Map<UUID, String> titlesOf(Collection<UUID> planIds) {
        Map<UUID, String> titles = new HashMap<>();
        if (planIds.isEmpty()) {
            return titles;
        }
        jdbc.query("SELECT id, title FROM plans WHERE id IN (:ids)", Map.of("ids", planIds),
                rs -> {
                    titles.put(rs.getObject("id", UUID.class), rs.getString("title"));
                });
        return titles;
    }
}
