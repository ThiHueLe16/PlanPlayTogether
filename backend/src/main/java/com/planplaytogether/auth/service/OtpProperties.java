package com.planplaytogether.auth.service;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.otp.*}: code lifetime, attempt and send limits (contract §3), the per-identifier cap on wrong codes,
 * the per-client-address cap on code requests, where magic links point, and the sender address of sign-in emails.
 */
@ConfigurationProperties("ppt.otp")
@Validated
public record OtpProperties(
        Duration ttl,
        int maxAttempts,
        int maxSendsPerWindow,
        Duration sendWindow,
        int maxFailedVerifiesPerWindow,
        Duration failedVerifyWindow,
        @Min(1) int maxRequestsPerIp,
        @NotNull Duration ipWindow,
        String magicLinkBaseUrl,
        String mailFrom) {
}
