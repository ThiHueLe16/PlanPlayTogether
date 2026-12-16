package com.planplaytogether.chat.api.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.util.UUID;

/**
 * {@code {"clientMsgId", "type": "TEXT"|"IMAGE", "body"?, "mediaId"?}} over REST and STOMP. {@code @Size} on
 * {@code body} is a coarse cap only; the service enforces 4000 code points and the TEXT/IMAGE rules.
 */
public record PostMessageRequest(@NotNull UUID clientMsgId, @NotNull String type, @Size(max = 20000) String body,
        UUID mediaId) {
}
