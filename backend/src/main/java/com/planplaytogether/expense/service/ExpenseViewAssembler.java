package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.FxRate;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.repository.ExpenseRepository;
import com.planplaytogether.expense.repository.ExpenseRow;
import com.planplaytogether.expense.repository.ExpenseSplitRepository;
import com.planplaytogether.expense.repository.SplitRow;
import com.planplaytogether.expense.repository.SplitStats;
import com.planplaytogether.itinerary.ItineraryEvents;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.Collection;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Component;

/**
 * Builds expense summaries and details with a fixed number of queries per page (no N+1, CLAUDE.md rule 11): the rows,
 * then one batch each for split stats, event titles, people and the plan's former members.
 */
@Component
public class ExpenseViewAssembler {

    private final ExpenseRepository expenses;
    private final ExpenseSplitRepository splits;
    private final ItineraryEvents events;
    private final PlanMembershipQuery memberships;
    private final UserAccounts users;
    private final MediaLibrary media;

    public ExpenseViewAssembler(ExpenseRepository expenses, ExpenseSplitRepository splits, ItineraryEvents events,
            PlanMembershipQuery memberships, UserAccounts users, MediaLibrary media) {
        this.expenses = expenses;
        this.splits = splits;
        this.events = events;
        this.memberships = memberships;
        this.users = users;
        this.media = media;
    }

    public List<ExpenseSummaryView> summaries(UUID planId, UUID me, List<ExpenseRow> rows) {
        if (rows.isEmpty()) {
            return List.of();
        }
        List<UUID> ids = rows.stream().map(ExpenseRow::id).toList();
        Map<UUID, SplitStats> stats = splits.statsFor(ids, me);
        Map<UUID, String> titles = events.titlesOf(
                rows.stream().map(ExpenseRow::eventId).filter(Objects::nonNull).toList());
        People people = people(planId, rows.stream().map(ExpenseRow::paidBy).toList());
        return rows.stream().map(row -> summary(row, stats.get(row.id()), titles, people)).toList();
    }

    public ExpenseDetailView detail(UUID planId, UUID me, UUID expenseId) {
        ExpenseRow row = expenses.findRow(expenseId).orElseThrow(ExpenseService::notFound);
        List<SplitRow> rows = splits.findByExpenses(List.of(expenseId)).getOrDefault(expenseId, List.of());
        Set<UUID> ids = new HashSet<>();
        ids.add(row.paidBy());
        ids.add(row.createdBy());
        rows.forEach(split -> ids.add(split.userId()));
        People people = people(planId, ids);
        Map<UUID, String> titles = row.eventId() == null ? Map.of() : events.titlesOf(List.of(row.eventId()));
        Long mine = rows.stream().filter(split -> split.userId().equals(me)).map(SplitRow::shareMinor).findFirst()
                .orElse(null);

        List<SplitView> splitViews = rows.stream()
                .map(split -> new SplitView(people.of(split.userId()), Money.of(split.shareMinor(), row.currency()),
                        split.sharesWeight()))
                .toList();
        MediaUrls receipt = row.receiptMediaId() == null ? null
                : media.urlsOf(List.of(row.receiptMediaId())).get(row.receiptMediaId());
        return new ExpenseDetailView(summary(row, new SplitStats(rows.size(), mine), titles, people), row.splitType(),
                splitViews, row.receiptMediaId(), receipt == null ? null : receipt.url(), people.of(row.createdBy()));
    }

    private static ExpenseSummaryView summary(ExpenseRow row, SplitStats stats, Map<UUID, String> eventTitles,
            People people) {
        SplitStats known = stats == null ? new SplitStats(0, null) : stats;
        return new ExpenseSummaryView(row.id(), row.title(), people.of(row.paidBy()),
                Money.of(row.amountMinor(), row.currency()),
                Money.of(row.originalAmountMinor(), row.originalCurrency()),
                new FxView(row.fxRate().setScale(FxRate.SCALE).toPlainString(), row.fxRateSource(), row.fxRateAsOf()),
                row.eventId(), row.eventId() == null ? null : eventTitles.get(row.eventId()),
                known.participantCount(),
                known.myShareMinor() == null ? null : Money.of(known.myShareMinor(), row.currency()),
                row.createdAt(), row.version());
    }

    private People people(UUID planId, Collection<UUID> ids) {
        return new People(users.summariesOf(ids), memberships.formerMemberIds(planId));
    }

    /** Summaries flagged as former members where they left the plan. Every id has a users row (FK). */
    private record People(Map<UUID, UserSummary> summaries, Set<UUID> former) {

        UserSummary of(UUID id) {
            return summaries.get(id).asFormerMember(former.contains(id));
        }
    }
}
