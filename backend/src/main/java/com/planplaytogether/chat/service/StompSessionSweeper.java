package com.planplaytogether.chat.service;

import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.ErrorResponse;
import java.time.Clock;
import java.util.Map;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import tools.jackson.databind.json.JsonMapper;

/**
 * Ends STOMP sessions whose access token expired, even if the client sends nothing: an ERROR frame with message
 * {@code TOKEN_EXPIRED} (STOMP closes the connection after it). The client refreshes and reconnects.
 */
@Component
public class StompSessionSweeper {

    private final StompSessionRegistry sessions;
    private final ObjectProvider<MessageChannel> clientOutbound;
    private final JsonMapper json;
    private final Clock clock;

    public StompSessionSweeper(StompSessionRegistry sessions,
            @Qualifier("clientOutboundChannel") ObjectProvider<MessageChannel> clientOutbound, JsonMapper json,
            Clock clock) {
        this.sessions = sessions;
        this.clientOutbound = clientOutbound;
        this.json = json;
        this.clock = clock;
    }

    @Scheduled(fixedDelayString = "${ppt.chat.session-sweep-delay:PT30S}")
    public void closeExpired() {
        for (String sessionId : sessions.expiredSessions(clock.instant())) {
            StompHeaderAccessor error = StompHeaderAccessor.create(StompCommand.ERROR);
            error.setMessage(ErrorCode.TOKEN_EXPIRED.name());
            error.setSessionId(sessionId);
            byte[] body = json.writeValueAsBytes(new ErrorResponse(ErrorCode.TOKEN_EXPIRED.name(),
                    "Your session token expired. Refresh it and reconnect.", Map.of(), UUID.randomUUID().toString()));
            clientOutbound.getObject().send(MessageBuilder.createMessage(body, error.getMessageHeaders()));
            sessions.disconnected(sessionId);
        }
    }
}
