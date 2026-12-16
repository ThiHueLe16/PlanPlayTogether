package com.planplaytogether.plan.api.dto;

import jakarta.validation.constraints.NotNull;
import java.util.UUID;

/** {@code POST /plans/{planId}/transfer-ownership} body. */
public record TransferOwnershipRequest(@NotNull UUID newOwnerId) {
}
