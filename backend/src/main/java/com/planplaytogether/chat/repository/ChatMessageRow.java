package com.planplaytogether.chat.repository;

import com.planplaytogether.chat.domain.ChatMessageType;
import com.planplaytogether.chat.domain.ChatRefType;
import java.time.Instant;
import java.util.UUID;

/** One chat message as read for the API; {@code refType}/{@code refId} only for SYSTEM messages. */
public record ChatMessageRow(UUID id, UUID planId, UUID clientMsgId, ChatMessageType type, UUID senderId,
        String body, UUID mediaId, ChatRefType refType, UUID refId, Instant createdAt) {
}
