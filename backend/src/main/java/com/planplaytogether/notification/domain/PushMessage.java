package com.planplaytogether.notification.domain;

import java.util.UUID;

/**
 * One notification as the provider gets it: {@code title} = the plan, {@code body} = what happened, the target for
 * the tap, and {@code collapseId} (the outbox dedupe key) so a resend replaces rather than repeats it on a device.
 */
public record PushMessage(String title, String body, UUID planId, PushTargetType targetType, UUID targetId,
        UUID collapseId) {
}
