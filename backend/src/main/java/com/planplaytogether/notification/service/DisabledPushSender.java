package com.planplaytogether.notification.service;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushMessage;
import com.planplaytogether.notification.domain.PushResult;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/** {@code ppt.push.provider=none}: pushes are off; devices may still register for later. */
@Component
@ConditionalOnProperty(name = "ppt.push.provider", havingValue = "none")
public class DisabledPushSender implements PushSender {

    @Override
    public boolean enabled() {
        return false;
    }

    @Override
    public PushResult send(PushDevice device, PushMessage message) {
        return PushResult.SENT;   // never queued, so never called; drops anything left from before
    }
}
