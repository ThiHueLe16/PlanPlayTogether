package com.planplaytogether.chat.service;

import com.planplaytogether.plan.MembershipEndedEvent;
import com.planplaytogether.plan.PlanDeletedEvent;
import org.springframework.stereotype.Component;
import org.springframework.transaction.event.TransactionPhase;
import org.springframework.transaction.event.TransactionalEventListener;

/**
 * Drops STOMP subscriptions as soon as a membership ends or a plan is deleted: synchronously right after that
 * transaction commits (in-memory only, cannot fail on the database), not in the asynchronous listener that writes
 * SYSTEM messages — a busy executor must not keep a former member subscribed. Subscriptions that race this are
 * caught by {@code StompAuthInterceptor}'s re-check after the broker registered them.
 */
@Component
public class PlanSubscriptionDropper {

    private final StompSessionRegistry sessions;

    public PlanSubscriptionDropper(StompSessionRegistry sessions) {
        this.sessions = sessions;
    }

    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
    void on(MembershipEndedEvent event) {
        sessions.dropMember(event.planId(), event.userId());
    }

    @TransactionalEventListener(phase = TransactionPhase.AFTER_COMMIT)
    void on(PlanDeletedEvent event) {
        sessions.dropPlan(event.planId());
    }
}
