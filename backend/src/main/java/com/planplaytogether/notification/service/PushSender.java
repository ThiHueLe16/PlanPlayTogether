package com.planplaytogether.notification.service;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushMessage;
import com.planplaytogether.notification.domain.PushResult;

/** Delivers to one device through the provider chosen by {@code ppt.push.provider}. */
public interface PushSender {

    /** {@code false}: pushes are off — nothing is queued or sent. */
    default boolean enabled() {
        return true;
    }

    PushResult send(PushDevice device, PushMessage message);
}
