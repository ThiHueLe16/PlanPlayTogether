package com.planplaytogether.expense;

import com.planplaytogether.common.money.Money;
import java.util.UUID;

/**
 * Published when a settlement is created, confirmed, rejected or cancelled, in that transaction; {@code status} is the
 * new one. The chat module will listen and post a SYSTEM message; until a listener exists, these get none.
 */
public record SettlementChangedEvent(UUID planId, UUID settlementId, UUID actorId, UUID fromUser, UUID toUser,
        Money amount, String status) {
}
