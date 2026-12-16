package com.planplaytogether.expense.repository;

import com.planplaytogether.expense.domain.SettlementStatus;
import java.time.Instant;
import java.util.UUID;

/** The columns of a settlement shown in the contract's {@code Settlement}. */
public record SettlementRow(UUID id, UUID fromUser, UUID toUser, long amountMinor, String currency,
        UUID proofMediaId, String note, SettlementStatus status, String rejectReason, Instant createdAt,
        Instant decidedAt, long version) {
}
