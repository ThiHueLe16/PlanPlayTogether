package com.planplaytogether.expense.api.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** {@code POST /settlements/{id}/reject}: why the creditor did not receive it (1–500 code points, checked by the service;
 * {@code @Size} is a coarse cap only). */
public record RejectSettlementRequest(@NotNull @Size(max = 5000) String reason) {
}
