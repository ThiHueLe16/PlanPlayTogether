package com.planplaytogether.chat.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.ErrorResponse;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.messaging.Message;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.messaging.simp.SimpMessageSendingOperations;
import org.springframework.messaging.simp.SimpMessageType;
import org.springframework.messaging.simp.broker.SimpleBrokerMessageHandler;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.stereotype.Component;

/**
 * This node's STOMP sessions: who they belong to, when their token expires, and which plan topics they subscribed
 * to. Membership ends or plan deletion remove those subscriptions from the (in-memory) simple broker, so a former
 * member stops receiving the plan's messages at once; the client is told on {@code /user/queue/errors}.
 * <p>Single node only, like the simple broker itself; a broker relay (multi-node) needs the same on every node.
 */
@Component
public class StompSessionRegistry {

    private record Session(UUID userId, Instant expiresAt, Map<String, UUID> planBySubscription) {
    }

    /** Plan-topic subscriptions one session may hold (bounds memory per connection). */
    static final int MAX_SUBSCRIPTIONS = 100;

    private final Map<String, Session> sessions = new ConcurrentHashMap<>();
    private final ObjectProvider<SimpleBrokerMessageHandler> broker;
    private final ObjectProvider<SimpMessageSendingOperations> template;

    public StompSessionRegistry(ObjectProvider<SimpleBrokerMessageHandler> broker,
            ObjectProvider<SimpMessageSendingOperations> template) {
        this.broker = broker;
        this.template = template;
    }

    /**
     * A second CONNECT on the same session is refused: it would replace the tracked subscriptions (and the user),
     * leaving broker subscriptions that a later membership change could no longer drop.
     */
    public void connected(String sessionId, UUID userId, Instant expiresAt) {
        if (sessions.putIfAbsent(sessionId, new Session(userId, expiresAt, new ConcurrentHashMap<>())) != null) {
            throw forbidden("This session is already connected.");
        }
    }

    /** Null if the session is unknown (never connected, or already gone). */
    public Instant expiresAt(String sessionId) {
        Session session = sessions.get(sessionId);
        return session == null ? null : session.expiresAt();
    }

    /** A reused subscription id or too many subscriptions → {@code FORBIDDEN} (the broker would keep the old one). */
    public void subscribed(String sessionId, String subscriptionId, UUID planId) {
        Session session = sessions.get(sessionId);
        if (session == null || subscriptionId == null) {
            throw forbidden("Subscribe with an id after CONNECT.");
        }
        if (session.planBySubscription().size() >= MAX_SUBSCRIPTIONS) {
            throw forbidden("Too many subscriptions on this connection.");
        }
        if (session.planBySubscription().putIfAbsent(subscriptionId, planId) != null) {
            throw forbidden("This subscription id is already in use.");
        }
    }

    public void unsubscribed(String sessionId, String subscriptionId) {
        Session session = sessions.get(sessionId);
        if (session != null) {
            session.planBySubscription().remove(subscriptionId);
        }
    }

    public void disconnected(String sessionId) {
        sessions.remove(sessionId);
    }

    /** Sessions whose token expired by {@code now}. */
    public List<String> expiredSessions(Instant now) {
        return sessions.entrySet().stream()
                .filter(entry -> !entry.getValue().expiresAt().isAfter(now))
                .map(Map.Entry::getKey)
                .toList();
    }

    /** The member left or was removed: their sessions lose this plan's subscriptions. */
    public void dropMember(UUID planId, UUID userId) {
        boolean dropped = false;
        for (Map.Entry<String, Session> entry : sessions.entrySet()) {
            if (entry.getValue().userId().equals(userId)) {
                dropped |= drop(entry.getKey(), entry.getValue(), planId);
            }
        }
        if (dropped) {
            notifyUser(userId, planId);
        }
    }

    /** The plan was deleted: every session loses its subscriptions. */
    public void dropPlan(UUID planId) {
        sessions.forEach((sessionId, session) -> {
            if (drop(sessionId, session, planId)) {
                notifyUser(session.userId(), planId);
            }
        });
    }

    /** One session loses its subscriptions to the plan (membership re-check after subscribing failed). */
    public void dropSession(String sessionId, UUID planId) {
        Session session = sessions.get(sessionId);
        if (session != null && drop(sessionId, session, planId)) {
            notifyUser(session.userId(), planId);
        }
    }

    private boolean drop(String sessionId, Session session, UUID planId) {
        SimpleBrokerMessageHandler handler = broker.getIfAvailable();
        boolean dropped = false;
        for (Map.Entry<String, UUID> subscription : session.planBySubscription().entrySet()) {
            if (subscription.getValue().equals(planId)) {
                session.planBySubscription().remove(subscription.getKey());
                if (handler != null) {
                    handler.getSubscriptionRegistry().unregisterSubscription(unsubscribe(sessionId, subscription.getKey()));
                }
                dropped = true;
            }
        }
        return dropped;
    }

    private void notifyUser(UUID userId, UUID planId) {
        template.getObject().convertAndSendToUser(userId.toString(), "/queue/errors",
                new ErrorResponse(ErrorCode.NOT_PLAN_MEMBER.name(), "You are no longer a member of this plan.",
                        Map.of("planId", planId), UUID.randomUUID().toString()));
    }

    private static DomainException forbidden(String message) {
        return new DomainException(ErrorCode.FORBIDDEN, message);
    }

    private static Message<byte[]> unsubscribe(String sessionId, String subscriptionId) {
        SimpMessageHeaderAccessor headers = SimpMessageHeaderAccessor.create(SimpMessageType.UNSUBSCRIBE);
        headers.setSessionId(sessionId);
        headers.setSubscriptionId(subscriptionId);
        return MessageBuilder.createMessage(new byte[0], headers.getMessageHeaders());
    }
}
