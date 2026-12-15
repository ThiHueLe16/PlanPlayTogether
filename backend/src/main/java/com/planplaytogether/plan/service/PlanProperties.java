package com.planplaytogether.plan.service;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

/** {@code ppt.plans.*}: how long a deleted plan can be restored, and the base of invite URLs ({@code <base>/<token>}). */
@ConfigurationProperties("ppt.plans")
public record PlanProperties(Duration restoreWindow, String inviteBaseUrl) {

    public PlanProperties {
        while (inviteBaseUrl != null && inviteBaseUrl.endsWith("/")) {
            inviteBaseUrl = inviteBaseUrl.substring(0, inviteBaseUrl.length() - 1);
        }
    }
}
