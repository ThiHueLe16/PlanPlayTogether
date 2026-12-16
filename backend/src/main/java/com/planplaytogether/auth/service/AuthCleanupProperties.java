package com.planplaytogether.auth.service;

import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.auth.*}: how long expired OTP challenges and refresh-token families are kept before
 * {@link AuthCleanupJob} deletes them. {@code cleanup-cron} is read directly by the job.
 */
@Validated
@ConfigurationProperties("ppt.auth")
public record AuthCleanupProperties(@NotNull Duration otpRetention, @NotNull Duration refreshTokenRetention) {

    /** A negative retention would move the cutoff into the future and delete live sign-ins. */
    public AuthCleanupProperties {
        if (otpRetention != null && otpRetention.isNegative()
                || refreshTokenRetention != null && refreshTokenRetention.isNegative()) {
            throw new IllegalArgumentException("ppt.auth.otp-retention and refresh-token-retention must not be negative");
        }
    }
}
