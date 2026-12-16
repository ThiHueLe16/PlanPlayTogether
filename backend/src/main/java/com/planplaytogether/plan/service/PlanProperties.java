package com.planplaytogether.plan.service;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.plans.*}: how long a deleted plan can be restored, the base of invite URLs ({@code <base>/<token>}), how
 * many plans one purge run deletes, how long purged plans keep a tombstone ({@code 410 PLAN_PURGED}), and how many
 * lookups of unknown invite codes one user may make per window ({@link InviteLookupLimiter}).
 * {@code purge-cron} is read directly by {@code PlanPurgeJob}.
 */
@Validated
@ConfigurationProperties("ppt.plans")
public record PlanProperties(@NotNull Duration restoreWindow, @NotBlank String inviteBaseUrl,
        @Positive int purgeBatchSize, @NotNull Duration tombstoneRetention, @Positive int inviteLookupFailures,
        @NotNull Duration inviteLookupWindow) {

    public PlanProperties {
        while (inviteBaseUrl != null && inviteBaseUrl.endsWith("/")) {
            inviteBaseUrl = inviteBaseUrl.substring(0, inviteBaseUrl.length() - 1);
        }
    }
}
