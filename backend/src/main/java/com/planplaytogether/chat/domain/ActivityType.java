package com.planplaytogether.chat.domain;

/** Signals on {@code /topic/plans/{planId}/activity} (contract §10): "refetch this", never the data itself. */
public enum ActivityType {
    EVENT_CHANGED, EXPENSE_CHANGED, BALANCES_CHANGED, SETTLEMENT_CHANGED, MEMBER_CHANGED, PLAN_DELETED, TYPING
}
