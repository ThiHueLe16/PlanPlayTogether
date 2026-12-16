package com.planplaytogether.plan;

import java.util.UUID;

/**
 * Something that keeps a member from leaving: a non-zero pairwise balance with {@code otherUserId} (plan-currency
 * minor units, + owed to the member) and/or a settlement between the two still waiting for confirmation
 * ({@code pendingSettlementId}, null if none; {@code netMinor} may then be 0).
 */
public record OpenBalance(UUID otherUserId, long netMinor, UUID pendingSettlementId) {

    public OpenBalance(UUID otherUserId, long netMinor) {
        this(otherUserId, netMinor, null);
    }
}
