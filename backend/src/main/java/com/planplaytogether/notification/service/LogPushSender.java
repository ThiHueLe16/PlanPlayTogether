package com.planplaytogether.notification.service;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushMessage;
import com.planplaytogether.notification.domain.PushResult;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.env.Environment;
import org.springframework.stereotype.Component;

/**
 * {@code ppt.push.provider=log}, dev and test only: logs what would be sent — the target and the environment, never
 * the token or the text.
 */
@Component
@ConditionalOnProperty(name = "ppt.push.provider", havingValue = "log")
public class LogPushSender implements PushSender {

    private static final Logger log = LoggerFactory.getLogger(LogPushSender.class);

    public LogPushSender(Environment environment) {
        if (!environment.matchesProfiles("dev | test")) {
            throw new IllegalStateException("ppt.push.provider=log is for the dev and test profiles only");
        }
    }

    @Override
    public PushResult send(PushDevice device, PushMessage message) {
        log.info("Push (log only) to a {} device: plan {}, opens {} {}", device.environment(), message.planId(),
                message.targetType(), message.targetId());
        return PushResult.SENT;
    }
}
