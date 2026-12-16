package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.time.Instant;
import java.util.UUID;

/**
 * The contract's {@code ExpenseSummary} (§8). {@code amount} is in plan currency; {@code eventTitle} only while the
 * event exists; {@code myShare} only when the caller is a participant.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ExpenseSummaryView(
        UUID id,
        String title,
        UserSummary paidBy,
        Money amount,
        Money original,
        FxView fx,
        UUID eventId,
        String eventTitle,
        int participantCount,
        Money myShare,
        Instant createdAt,
        long version) {
}
