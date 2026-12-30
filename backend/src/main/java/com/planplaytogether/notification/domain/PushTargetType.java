package com.planplaytogether.notification.domain;

/** What a tapped notification opens in the app (contract §12). */
public enum PushTargetType {
    CHAT, EVENT, EXPENSE, SETTLEMENT, PLAN
}
