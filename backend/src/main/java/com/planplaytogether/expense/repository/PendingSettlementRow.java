package com.planplaytogether.expense.repository;

import java.util.UUID;

/** A settlement waiting for the creditor's confirmation. */
public record PendingSettlementRow(UUID id, UUID fromUser, UUID toUser) {
}
