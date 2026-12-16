package com.planplaytogether.chat.api;

import java.security.Principal;
import java.util.UUID;

/** The STOMP session's user; its name (the user id) addresses {@code /user/queue/…} destinations. */
public record StompPrincipal(UUID userId) implements Principal {

    @Override
    public String getName() {
        return userId.toString();
    }
}
