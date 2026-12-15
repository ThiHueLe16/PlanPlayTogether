package com.planplaytogether.plan;

import java.util.UUID;

/**
 * The membership check every plan-scoped endpoint and STOMP subscription must run first (CLAUDE.md rule 9,
 * contract §1 "Plan scope"). Unknown or soft-deleted plan → {@code 404 PLAN_NOT_FOUND}; not an ACTIVE member →
 * {@code 403 NOT_PLAN_MEMBER}; {@link #requireOwner} additionally → {@code 403 FORBIDDEN} for non-owners.
 */
public interface PlanAccessGuard {

    PlanAccess requireActiveMember(UUID planId, UUID userId);

    PlanAccess requireOwner(UUID planId, UUID userId);
}
