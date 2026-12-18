package com.planplaytogether.chat;

import java.util.UUID;

/**
 * Published when a member's TEXT or IMAGE message was stored (never for a resend of the same {@code clientMsgId}),
 * in the posting transaction. {@code type} is {@code TEXT} or {@code IMAGE}; {@code body} is the text or the image's
 * caption, possibly {@code null}. Notification turns it into pushes.
 */
public record ChatMessagePostedEvent(UUID planId, UUID messageId, UUID senderId, String type, String body) {
}
