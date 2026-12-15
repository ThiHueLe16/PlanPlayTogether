package com.planplaytogether.plan.service;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code ppt.plans.*}: how long a deleted plan can be restored, the base of invite URLs ({@code <base>/<token>}), how
 * many plans one purge run deletes, and how long purged plans keep a tombstone ({@code 410 PLAN_PURGED}).
 * {@code purge-cron} is read directly by {@code PlanPurgeJob}.
 */
@ConfigurationProperties("ppt.plans")
public record PlanProperties(Duration restoreWindow, String inviteBaseUrl, int purgeBatchSize,
        Duration tombstoneRetention) {

    public PlanProperties {
        while (inviteBaseUrl != null && inviteBaseUrl.endsWith("/")) {
            inviteBaseUrl = inviteBaseUrl.substring(0, inviteBaseUrl.length() - 1);
        }
    }
}
