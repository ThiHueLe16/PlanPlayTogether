package com.planplaytogether.plan;

import java.util.Set;
import java.util.UUID;

/** Membership facts other modules need (e.g. expense: payer and participants must be ACTIVE members). */
public interface PlanMembershipQuery {

    Set<UUID> activeMemberIds(UUID planId);

    /** Members who LEFT or were REMOVED; shown as "Former member" next to old expenses and messages. */
    Set<UUID> formerMemberIds(UUID planId);

    /** Whether the person is a guest of the plan (added by name, no account: can't settle or own). */
    boolean isGuest(UUID planId, UUID userId);
}
