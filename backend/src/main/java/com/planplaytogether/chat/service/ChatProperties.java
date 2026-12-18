package com.planplaytogether.chat.service;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.chat.*}: messages per user and minute (REST and STOMP together), the minimum gap between two typing
 * signals of one user in one plan, how long {@code plan_activity} rows (the section badges) are kept.
 * {@code session-sweep-delay} is read by {@code StompSessionSweeper}, {@code activity-cleanup-cron} by
 * {@code PlanActivityCleanupJob}.
 */
@Validated
@ConfigurationProperties("ppt.chat")
public record ChatProperties(@Positive int messagesPerMinute, @NotNull Duration typingInterval,
        @NotNull Duration activityRetention) {
}
