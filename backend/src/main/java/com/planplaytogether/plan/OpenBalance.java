package com.planplaytogether.plan;

import java.util.UUID;

/** A non-zero pairwise balance between a member and {@code otherUserId}, in plan-currency minor units (+ owed to the member). */
public record OpenBalance(UUID otherUserId, long netMinor) {
}
