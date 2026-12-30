package com.planplaytogether.notification.repository;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushTargetType;
import java.util.UUID;

/**
 * A claimed notification for one device; {@code muted}: the recipient muted the plan since it was queued.
 * {@link #toString} hides the device token and the text.
 */
public record PushOutboxRow(long id, UUID notificationId, PushDevice device, UUID userId, UUID planId, String title,
        String body, PushTargetType targetType, UUID targetId, int attempts, boolean muted) {

    @Override
    public String toString() {
        return "PushOutboxRow[" + id + "]";
    }
}
