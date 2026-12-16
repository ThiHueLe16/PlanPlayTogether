package com.planplaytogether.chat.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.user.UserSummary;
import java.time.Instant;
import java.util.UUID;

/** The contract's {@code ChatMessage} (§9); {@code sender} is omitted for SYSTEM messages. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record ChatMessageView(UUID id, UUID clientMsgId, String type, UserSummary sender, String body,
        String imageUrl, ChatRefView ref, Instant createdAt) {
}
