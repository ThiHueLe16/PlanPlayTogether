package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.plan.PlanBalances;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.PlanUnread;
import com.planplaytogether.plan.PlanUnreadCounts;
import com.planplaytogether.plan.repository.MemberPreviewRow;
import com.planplaytogether.plan.repository.PlanCardRow;
import com.planplaytogether.plan.repository.PlanDetailRow;
import com.planplaytogether.plan.repository.PlanMemberRepository;
import com.planplaytogether.plan.repository.PlanRepository;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.time.LocalDate;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashMap;
import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.stereotype.Component;

/**
 * Builds {@code PlanSummary}/{@code PlanDetail} for any number of plans with a fixed number of queries (no N+1):
 * one for member previews + counts, one for the user summaries, one for the cover URLs, one each for balances and
 * unread counts (via the expense/chat extension points; zero while those modules are absent).
 */
@Component
public class PlanViewAssembler {

    private final PlanRepository plans;
    private final PlanMemberRepository members;
    private final UserAccounts users;
    private final ObjectProvider<PlanBalances> balances;
    private final ObjectProvider<PlanUnreadCounts> unreadCounts;
    private final MediaLibrary media;

    public PlanViewAssembler(PlanRepository plans, PlanMemberRepository members, UserAccounts users,
            ObjectProvider<PlanBalances> balances, ObjectProvider<PlanUnreadCounts> unreadCounts, MediaLibrary media) {
        this.plans = plans;
        this.members = members;
        this.users = users;
        this.balances = balances;
        this.unreadCounts = unreadCounts;
        this.media = media;
    }

    public List<PlanSummaryView> summaries(UUID userId, List<PlanCardRow> cards) {
        if (cards.isEmpty()) {
            return List.of();
        }
        List<UUID> planIds = cards.stream().map(PlanCardRow::id).toList();
        Previews previews = previews(planIds);
        PlanBalances balanceSource = balances.getIfAvailable();
        Map<UUID, Long> nets = balanceSource == null ? Map.of() : balanceSource.netByPlan(userId, planIds);
        PlanUnreadCounts unreadSource = unreadCounts.getIfAvailable();
        Map<UUID, Instant> joinedAt = new LinkedHashMap<>();
        cards.stream().filter(card -> card.joinedAt() != null)   // no join time found: nothing reads as unread
                .forEach(card -> joinedAt.put(card.id(), card.joinedAt()));
        Map<UUID, PlanUnread> unread = unreadSource == null ? Map.of() : unreadSource.unreadByPlan(userId, joinedAt);
        List<UUID> coverIds = cards.stream().map(PlanCardRow::coverMediaId).filter(Objects::nonNull).toList();
        Map<UUID, MediaUrls> covers = coverIds.isEmpty() ? Map.of() : media.urlsOf(coverIds);

        List<PlanSummaryView> views = new ArrayList<>(cards.size());
        for (PlanCardRow card : cards) {
            PlanUnread planUnread = unread.getOrDefault(card.id(), PlanUnread.NONE);
            views.add(new PlanSummaryView(card.id(), card.title(), card.destination(), card.startDate(),
                    card.endDate(), card.currency(), coverUrl(covers, card.coverMediaId()), previews.avatars(card.id()),
                    previews.memberCount(card.id()), planUnread.total(), planUnread,
                    Money.of(nets.getOrDefault(card.id(), 0L), card.currency())));
        }
        return views;
    }

    /** {@code PlanDetail} of a non-deleted plan for a member with the given role. */
    public PlanDetailView detail(UUID userId, UUID planId, PlanRole myRole) {
        PlanDetailRow plan = plans.findDetail(planId)
                .orElseThrow(() -> new DomainException(ErrorCode.PLAN_NOT_FOUND, "This plan does not exist."));
        PlanCardRow card = new PlanCardRow(plan.id(), plan.title(), plan.destination(), plan.startDate(),
                plan.endDate(), plan.currency(), plan.coverMediaId(),
                members.findActiveJoinedAt(planId, userId).orElse(null));   // the badges on the plan screen
        PlanSummaryView summary = summaries(userId, List.of(card)).getFirst();
        UserSummary createdBy = users.summariesOf(List.of(plan.createdBy())).get(plan.createdBy());
        return new PlanDetailView(summary, plan.description(), days(plan.startDate(), plan.endDate()), myRole,
                createdBy, plan.version());
    }

    /** The pre-signed URL of a plan's cover; {@code null} without a cover. */
    public String coverUrlOf(UUID coverMediaId) {
        return coverMediaId == null ? null : coverUrl(media.urlsOf(List.of(coverMediaId)), coverMediaId);
    }

    private Previews previews(List<UUID> planIds) {
        List<MemberPreviewRow> rows = members.findMemberPreviews(planIds);
        Set<UUID> userIds = new HashSet<>();
        rows.forEach(row -> userIds.add(row.getUserId()));
        Map<UUID, UserSummary> summaries = users.summariesOf(userIds);

        Map<UUID, List<UserSummary>> avatars = new HashMap<>();
        Map<UUID, Long> counts = new HashMap<>();
        for (MemberPreviewRow row : rows) {
            UserSummary summary = summaries.get(row.getUserId());
            if (summary != null) {
                avatars.computeIfAbsent(row.getPlanId(), id -> new ArrayList<>()).add(summary);
            }
            counts.put(row.getPlanId(), row.getMemberCount());
        }
        return new Previews(avatars, counts);
    }

    private static String coverUrl(Map<UUID, MediaUrls> covers, UUID coverMediaId) {
        MediaUrls urls = coverMediaId == null ? null : covers.get(coverMediaId);
        return urls == null ? null : urls.url();
    }

    private static List<LocalDate> days(LocalDate start, LocalDate end) {
        return start.datesUntil(end.plusDays(1)).toList();
    }

    private record Previews(Map<UUID, List<UserSummary>> avatarsByPlan, Map<UUID, Long> countByPlan) {

        List<UserSummary> avatars(UUID planId) {
            return avatarsByPlan.getOrDefault(planId, List.of());
        }

        long memberCount(UUID planId) {
            return countByPlan.getOrDefault(planId, 0L);
        }
    }
}
