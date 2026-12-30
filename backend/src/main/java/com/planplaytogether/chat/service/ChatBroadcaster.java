package com.planplaytogether.chat.service;

import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.messaging.simp.SimpMessageSendingOperations;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * Sends to the plan topics (contract §10). New messages and activity signals go out only after their transaction
 * committed, so nobody sees a change that then rolls back. A failed send is logged, never thrown: the data is saved and clients
 * catch up through the REST list.
 */
@Component
public class ChatBroadcaster {

    private static final Logger log = LoggerFactory.getLogger(ChatBroadcaster.class);

    /** Lazy: the broker's template is built by the WebSocket configuration, which depends on chat services. */
    private final ObjectProvider<SimpMessageSendingOperations> template;

    public ChatBroadcaster(ObjectProvider<SimpMessageSendingOperations> template) {
        this.template = template;
    }

    public void messageAfterCommit(UUID planId, ChatMessageView message) {
        afterCommit(() -> message(planId, message));
    }

    public void message(UUID planId, ChatMessageView message) {
        send("/topic/plans/" + planId + "/messages", message);
    }

    /**
     * After the current transaction (if any) committed: a client refetching on the signal must find what changed —
     * also the {@code plan_activity} row the listener writes in the same transaction (the badges).
     */
    public void activity(UUID planId, ActivitySignal signal) {
        afterCommit(() -> send("/topic/plans/" + planId + "/activity", signal));
    }

    private void send(String destination, Object payload) {
        try {
            template.getObject().convertAndSend(destination, payload);
        } catch (RuntimeException ex) {
            log.warn("STOMP broadcast to {} failed: {}", destination, ex.toString());
        }
    }

    private static void afterCommit(Runnable action) {
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            action.run();
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                action.run();
            }
        });
    }
}
