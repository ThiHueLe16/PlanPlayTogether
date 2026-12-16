package com.planplaytogether.chat.repository;

import java.util.UUID;

/** The message a sender's {@code clientMsgId} already belongs to. */
public record ClientMessageRef(UUID messageId, UUID planId) {
}
