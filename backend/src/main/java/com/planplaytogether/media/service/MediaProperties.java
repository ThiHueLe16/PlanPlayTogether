package com.planplaytogether.media.service;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.media.*}: uploads per user and hour, how long an upload may stay PENDING or READY-but-unattached before
 * the cleanup job removes it, and how many objects one cleanup batch deletes. {@code cleanup-cron} is read by
 * {@code MediaCleanupJob}.
 */
@Validated
@ConfigurationProperties("ppt.media")
public record MediaProperties(@Positive int uploadsPerHour, @NotNull Duration pendingUploadTtl,
        @NotNull Duration unattachedTtl, @Positive int cleanupBatchSize) {
}
