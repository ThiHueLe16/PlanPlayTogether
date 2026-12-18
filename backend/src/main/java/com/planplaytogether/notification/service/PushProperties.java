package com.planplaytogether.notification.service;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.push.*}: the provider, the queue batch per dispatch run, how often a failing notification is tried
 * (backoff doubles from {@code retry-delay}, at most {@code max-retry-delay}), the devices kept per user and how long
 * dedupe keys are kept. {@code dispatch-cron} / {@code dedupe-cleanup-cron} are read by the jobs.
 */
@Validated
@ConfigurationProperties("ppt.push")
public record PushProperties(
        @NotNull PushProvider provider,
        @Min(1) @Max(1000) int batchSize,
        @Min(1) int maxAttempts,
        @NotNull Duration retryDelay,
        @NotNull Duration maxRetryDelay,
        @Min(1) int maxDevicesPerUser,
        @NotNull Duration dedupeRetention) {
}
