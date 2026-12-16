package com.planplaytogether.chat.service;

import java.util.UUID;

/** A member's message as sent over REST or STOMP; {@code type} is checked by the service (TEXT or IMAGE). */
public record ChatMessageInput(UUID clientMsgId, String type, String body, UUID mediaId) {
}
