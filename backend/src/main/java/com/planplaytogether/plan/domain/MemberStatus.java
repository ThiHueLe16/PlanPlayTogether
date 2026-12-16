package com.planplaytogether.plan.domain;

/** Membership state. Rows are never deleted, so former members still resolve for old expenses and messages. */
public enum MemberStatus {
    ACTIVE,
    LEFT,
    REMOVED
}
