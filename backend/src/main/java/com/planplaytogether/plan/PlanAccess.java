package com.planplaytogether.plan;

import java.time.LocalDate;
import java.util.UUID;

/** Proof that the caller is an ACTIVE member of a non-deleted plan, with what plan-scoped code usually needs next. */
public record PlanAccess(UUID planId, UUID userId, String currency, LocalDate startDate, LocalDate endDate,
        PlanRole role) {

    public boolean isOwner() {
        return role == PlanRole.OWNER;
    }
}
