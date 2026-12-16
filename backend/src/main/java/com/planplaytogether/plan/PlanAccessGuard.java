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

    /**
     * {@link #requireActiveMember} after taking a {@code FOR SHARE} lock on the plan row, held until the caller's
     * transaction ends (one must be active). Use it for every write of plan content (events, expenses, settlements):
     * plan edits (dates, currency), membership changes (leave/remove need a zero balance) and deletion take
     * {@code FOR UPDATE} on the same row, so they wait for the write and then see it — and the write sees their result.
     */
    PlanAccess lockForContentChange(UUID planId, UUID userId);
}
