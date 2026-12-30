package com.planplaytogether.plan.service;

import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.plan.domain.PlanListSort;
import com.planplaytogether.plan.domain.PlanStatusFilter;
import com.planplaytogether.plan.repository.PlanDateListRepository;
import com.planplaytogether.plan.repository.PlanDateRow;
import com.planplaytogether.plan.repository.PlanListKey;
import java.time.Clock;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code GET /plans} (contract §6). Without {@code sort} and {@code status} it is exactly the original list (most
 * recently joined first, {@link PlanService#myPlans}); with either, my plans are ordered and filtered by their dates
 * as seen on the caller's {@code today} (default: today in UTC).
 */
@Service
public class PlanListService {

    private final PlanService plans;
    private final PlanDateListRepository dated;
    private final PlanViewAssembler views;
    private final Clock clock;

    public PlanListService(PlanService plans, PlanDateListRepository dated, PlanViewAssembler views, Clock clock) {
        this.plans = plans;
        this.dated = dated;
        this.views = views;
        this.clock = clock;
    }

    @Transactional(readOnly = true)
    public CursorPage<PlanSummaryView> myPlans(UUID userId, PlanListSort sort, PlanStatusFilter status,
            LocalDate today, String cursor, int limit) {
        if (sort == null && status == null) {
            return plans.myPlans(userId, cursor, limit);
        }
        PlanListSort order = sort == null ? PlanListSort.SMART : sort;
        PlanStatusFilter keep = status == null ? PlanStatusFilter.ALL : status;
        LocalDate day = today == null ? LocalDate.now(clock) : today;
        PlanListKey after = cursor == null || cursor.isBlank() ? null : PlanListCursor.decode(cursor, order, keep, day);

        List<PlanDateRow> rows = dated.page(userId, order, keep, day, after, limit + 1);   // +1: is there more?
        boolean more = rows.size() > limit;
        List<PlanDateRow> page = more ? rows.subList(0, limit) : rows;
        String next = more ? new PlanListCursor(order, keep, day, page.getLast().key()).encode() : null;
        return new CursorPage<>(views.summaries(userId, page.stream().map(PlanDateRow::card).toList()), next);
    }
}
