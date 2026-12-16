package com.planplaytogether.expense.api.dto;

import com.planplaytogether.expense.domain.SplitType;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.UUID;

/**
 * {@code POST /plans/{planId}/expenses}. Sizes here are only ceilings against oversized bodies; the contract's rules
 * (title, FX, split) are checked by the service. {@code fx} only when the currency differs from the plan's.
 */
public record CreateExpenseRequest(
        @NotNull @Size(max = 1000) String title,
        UUID eventId,
        @NotNull UUID paidBy,
        @NotNull @Valid MoneyRequest original,
        @Valid FxRequest fx,
        @NotNull SplitType splitType,
        @NotNull @Size(max = 500) List<@NotNull @Valid ParticipantRequest> participants,
        UUID receiptMediaId) {
}
