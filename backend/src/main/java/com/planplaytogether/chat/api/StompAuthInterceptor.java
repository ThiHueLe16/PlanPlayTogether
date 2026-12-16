package com.planplaytogether.chat.api;

import com.planplaytogether.chat.service.StompSessionRegistry;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.security.AccessTokenService;
import com.planplaytogether.common.security.VerifiedAccessToken;
import com.planplaytogether.plan.PlanAccessGuard;
import java.security.Principal;
import java.time.Clock;
import java.time.Instant;
import java.util.UUID;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.springframework.messaging.Message;
import org.springframework.messaging.MessageChannel;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.MessageHandler;
import org.springframework.messaging.simp.broker.SimpleBrokerMessageHandler;
import org.springframework.messaging.support.ExecutorChannelInterceptor;
import org.springframework.messaging.support.MessageHeaderAccessor;
import org.springframework.stereotype.Component;

/**
 * Every inbound STOMP frame passes here (contract §10, CLAUDE.md rule 9):
 * <ul>
 * <li>CONNECT needs {@code Authorization: Bearer <accessToken>}; the session remembers the user and the expiry.</li>
 * <li>Later frames after the token expired → ERROR {@code TOKEN_EXPIRED}.</li>
 * <li>SUBSCRIBE only to {@code /topic/plans/{planId}/messages|activity} as an ACTIVE member, or to
 *     {@code /user/queue/errors}.</li>
 * <li>SEND only to {@code /app/plans/{planId}/messages|typing}; never straight to a broker topic, which would let a
 *     client forge messages.</li>
 * <li>Every other client command (MESSAGE, ACK, NACK, BEGIN …) is refused: a client-sent MESSAGE would otherwise go
 *     straight to the broker's subscribers.</li>
 * <li>A second CONNECT on a session and a reused subscription id are refused ({@link StompSessionRegistry}).</li>
 * </ul>
 * After the broker registered a plan subscription, membership is checked once more: a removal that committed while
 * the SUBSCRIBE was in flight would otherwise leave a subscription nobody drops.
 */
@Component
public class StompAuthInterceptor implements ExecutorChannelInterceptor {

    private static final Pattern PLAN_TOPIC = Pattern.compile("^/topic/plans/([0-9a-f-]{36})/(messages|activity)$");
    private static final Pattern APP_DESTINATION = Pattern.compile("^/app/plans/[0-9a-f-]{36}/(messages|typing)$");
    private static final String ERROR_QUEUE = "/user/queue/errors";

    private final AccessTokenService tokens;
    private final PlanAccessGuard access;
    private final StompSessionRegistry sessions;
    private final Clock clock;

    public StompAuthInterceptor(AccessTokenService tokens, PlanAccessGuard access, StompSessionRegistry sessions,
            Clock clock) {
        this.tokens = tokens;
        this.access = access;
        this.sessions = sessions;
        this.clock = clock;
    }

    @Override
    public Message<?> preSend(Message<?> message, MessageChannel channel) {
        StompHeaderAccessor stomp = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (stomp == null || stomp.getCommand() == null) {
            return message;   // heartbeat
        }
        switch (stomp.getCommand()) {
            case CONNECT, STOMP -> connect(stomp);
            case SUBSCRIBE -> subscribe(stomp, requireLive(stomp));
            case SEND -> {
                requireLive(stomp);
                if (stomp.getDestination() == null || !APP_DESTINATION.matcher(stomp.getDestination()).matches()) {
                    throw forbidden();
                }
            }
            case UNSUBSCRIBE -> sessions.unsubscribed(stomp.getSessionId(), stomp.getSubscriptionId());
            case DISCONNECT -> sessions.disconnected(stomp.getSessionId());
            default -> throw forbidden();   // server-only or unused commands
        }
        return message;
    }

    @Override
    public void afterMessageHandled(Message<?> message, MessageChannel channel, MessageHandler handler,
            Exception ex) {
        if (ex != null || !(handler instanceof SimpleBrokerMessageHandler)) {
            return;
        }
        StompHeaderAccessor stomp = MessageHeaderAccessor.getAccessor(message, StompHeaderAccessor.class);
        if (stomp == null || stomp.getCommand() != StompCommand.SUBSCRIBE || stomp.getDestination() == null
                || !(stomp.getUser() instanceof StompPrincipal principal)) {
            return;
        }
        Matcher topic = PLAN_TOPIC.matcher(stomp.getDestination());
        if (!topic.matches()) {
            return;
        }
        UUID planId = UUID.fromString(topic.group(1));
        try {
            access.requireActiveMember(planId, principal.userId());
        } catch (DomainException removedMeanwhile) {
            sessions.dropSession(stomp.getSessionId(), planId);
        }
    }

    private void connect(StompHeaderAccessor stomp) {
        String header = stomp.getFirstNativeHeader("Authorization");
        if (header == null || !header.regionMatches(true, 0, "Bearer ", 0, 7)) {
            throw new DomainException(ErrorCode.UNAUTHENTICATED, "Send 'Authorization: Bearer <token>' in CONNECT.");
        }
        stomp.removeNativeHeader("Authorization");   // never carried further (or into logs) with the frame
        VerifiedAccessToken token = tokens.verifyWithExpiry(header.substring(7).strip());
        sessions.connected(stomp.getSessionId(), token.userId(), token.expiresAt());
        stomp.setUser(new StompPrincipal(token.userId()));
    }

    private UUID requireLive(StompHeaderAccessor stomp) {
        Principal user = stomp.getUser();
        Instant expiresAt = sessions.expiresAt(stomp.getSessionId());
        if (!(user instanceof StompPrincipal principal) || expiresAt == null) {
            throw new DomainException(ErrorCode.UNAUTHENTICATED, "Connect with a valid access token first.");
        }
        if (!expiresAt.isAfter(clock.instant())) {
            throw new DomainException(ErrorCode.TOKEN_EXPIRED, "Your session token expired. Refresh and reconnect.");
        }
        return principal.userId();
    }

    private void subscribe(StompHeaderAccessor stomp, UUID userId) {
        String destination = stomp.getDestination();
        if (ERROR_QUEUE.equals(destination)) {
            return;
        }
        Matcher topic = destination == null ? null : PLAN_TOPIC.matcher(destination);
        if (topic == null || !topic.matches()) {
            throw forbidden();
        }
        UUID planId;
        try {
            planId = UUID.fromString(topic.group(1));
        } catch (IllegalArgumentException ex) {
            throw forbidden();
        }
        access.requireActiveMember(planId, userId);
        sessions.subscribed(stomp.getSessionId(), stomp.getSubscriptionId(), planId);
    }

    private static DomainException forbidden() {
        return new DomainException(ErrorCode.FORBIDDEN, "This destination is not available.");
    }
}
