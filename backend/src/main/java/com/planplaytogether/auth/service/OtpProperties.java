package com.planplaytogether.auth.service;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code ppt.otp.*}: code lifetime, attempt and send limits (contract §3), the per-identifier cap on wrong codes,
 * where magic links point, and the sender address of sign-in emails.
 */
@ConfigurationProperties("ppt.otp")
public record OtpProperties(
        Duration ttl,
        int maxAttempts,
        int maxSendsPerWindow,
        Duration sendWindow,
        int maxFailedVerifiesPerWindow,
        Duration failedVerifyWindow,
        String magicLinkBaseUrl,
        String mailFrom) {
}
