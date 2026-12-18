package com.planplaytogether.notification.service;

/** {@code ppt.push.provider}. */
public enum PushProvider {
    /** Nothing is queued or sent (the default until APNs credentials exist). */
    NONE,
    /** Dev and test: every notification is logged (no token, no text) instead of sent. */
    LOG
}
