package com.planplaytogether.expense.service;

import java.util.UUID;

/** {@code POST /plans/{planId}/settlements} as the client sent it, before the service checks it. */
public record SettlementInput(UUID toUserId, long amountMinor, String currency, UUID proofMediaId, String note) {
}
