package com.planplaytogether.expense.domain;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.util.Locale;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;

/**
 * The only legal settlement transitions:
 * <pre>
 * PENDING_CONFIRMATION ──CONFIRM (creditor)──▶ CONFIRMED
 *                      ──REJECT  (creditor)──▶ REJECTED
 *                      ──CANCEL  (debtor)  ──▶ CANCELLED
 * </pre>
 * All other states are terminal; after a rejection the debtor creates a new settlement.
 * The actor is checked first, so someone who may not act on a settlement learns nothing about its state.
 */
public final class SettlementStateMachine {

    public SettlementStatus transition(SettlementStatus current, SettlementAction action, UUID actor, UUID debtor,
                                       UUID creditor) {
        Objects.requireNonNull(current, "current");
        Objects.requireNonNull(action, "action");
        Objects.requireNonNull(actor, "actor");
        Objects.requireNonNull(debtor, "debtor");
        Objects.requireNonNull(creditor, "creditor");

        UUID allowedActor = action == SettlementAction.CANCEL ? debtor : creditor;
        if (!actor.equals(allowedActor)) {
            String who = action == SettlementAction.CANCEL ? "the person who paid" : "the person who was paid";
            throw new DomainException(ErrorCode.FORBIDDEN,
                    "Only " + who + " can " + action.name().toLowerCase(Locale.ROOT) + " this settlement.",
                    Map.of("action", action.name()));
        }
        if (current.isTerminal()) {
            throw new DomainException(ErrorCode.INVALID_SETTLEMENT_TRANSITION,
                    "This settlement is already " + current.name().toLowerCase(Locale.ROOT).replace('_', ' ') + ".",
                    Map.of("status", current.name(), "action", action.name()));
        }
        return switch (action) {
            case CONFIRM -> SettlementStatus.CONFIRMED;
            case REJECT -> SettlementStatus.REJECTED;
            case CANCEL -> SettlementStatus.CANCELLED;
        };
    }
}
