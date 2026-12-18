package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.plan.PlanUnread;
import com.planplaytogether.user.UserSummary;
import java.time.LocalDate;
import java.util.List;
import java.util.UUID;

/**
 * The contract's {@code PlanSummary} (§6), returned as-is by the API. {@code coverUrl} is absent while the plan has
 * no cover; it is a short-lived pre-signed URL. {@code unreadCount} = {@code unread.total()} (the plan list badge).
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PlanSummaryView(
        UUID id,
        String title,
        String destination,
        LocalDate startDate,
        LocalDate endDate,
        String currency,
        String coverUrl,
        List<UserSummary> memberAvatars,
        long memberCount,
        int unreadCount,
        PlanUnread unread,
        Money myNetBalance) {
}
