package com.planplaytogether.chat.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.user.UserSummary;
import java.util.UUID;

/** Payload on {@code /topic/plans/{planId}/activity}: {@code {"type", "entityId"?, "actor"}}. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ActivitySignal(String type, UUID entityId, UserSummary actor) {
}
