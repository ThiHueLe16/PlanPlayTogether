package com.planplaytogether.plan;

/** A member's role in a plan. Exactly one ACTIVE OWNER per plan (unique index {@code plan_members_one_active_owner_idx}). */
public enum PlanRole {
    OWNER,
    MEMBER
}
