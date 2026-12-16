package com.planplaytogether.expense.api.dto;

import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.UUID;

/** {@code POST /plans/{planId}/settlements}: the caller (debtor) paid {@code toUserId}; proof = a READY PROOF upload.
 * {@code @Size} on {@code note} is a coarse cap only; the service enforces 500 code points. */
public record CreateSettlementRequest(
        @NotNull UUID toUserId,
        @NotNull @Valid MoneyRequest amount,
        @NotNull UUID proofMediaId,
        @Size(max = 5000) String note) {
}
