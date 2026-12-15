package com.planplaytogether.expense.api.dto;

import com.planplaytogether.expense.domain.SplitType;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.List;
import java.util.UUID;

/**
 * {@code PATCH /expenses/{expenseId}}: the whole expense as for create (absent optional fields are cleared, e.g. no
 * {@code eventId} = plan level) plus the {@code version} it was based on.
 */
public record UpdateExpenseRequest(
        @NotNull @Size(max = 1000) String title,
        UUID eventId,
        @NotNull UUID paidBy,
        @NotNull @Valid MoneyRequest original,
        @Valid FxRequest fx,
        @NotNull SplitType splitType,
        @NotNull @Size(max = 500) List<@NotNull @Valid ParticipantRequest> participants,
        UUID receiptMediaId,
        @NotNull Long version) {
}
