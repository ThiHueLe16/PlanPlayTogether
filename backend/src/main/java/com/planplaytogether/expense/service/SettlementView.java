package com.planplaytogether.expense.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.user.UserSummary;
import java.time.Instant;
import java.util.UUID;

/**
 * The contract's {@code Settlement} (§8). {@code proofUrl} is pre-signed (15 min); {@code rejectReason} only when
 * REJECTED; {@code decidedAt} once it is no longer pending.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record SettlementView(
        UUID id,
        UserSummary from,
        UserSummary to,
        Money amount,
        String proofUrl,
        String note,
        String status,
        String rejectReason,
        Instant createdAt,
        Instant decidedAt,
        long version) {
}
