package com.planplaytogether.chat.api.dto;

import jakarta.validation.constraints.NotNull;
import java.util.UUID;

/** {@code POST /plans/{planId}/messages/read}: the newest message the client has shown. */
public record MarkReadRequest(@NotNull UUID lastReadMessageId) {
}
