package com.planplaytogether.auth.service;

import com.planplaytogether.auth.repository.OtpChallengeRepository;
import com.planplaytogether.auth.repository.RefreshTokenRepository;
import java.time.Clock;
import java.time.Instant;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Daily ({@code ppt.auth.cleanup-cron}, UTC): deletes OTP challenges that expired more than {@code otp-retention}
 * ago, and refresh tokens that expired more than {@code refresh-token-retention} ago (revoked ones, or whole families
 * whose newest token expired). Nothing it deletes could still sign anyone in; revoked tokens within their lifetime stay
 * for reuse detection. Idempotent, so running on several nodes at once only repeats work.
 */
@Component
public class AuthCleanupJob {

    private static final Logger log = LoggerFactory.getLogger(AuthCleanupJob.class);

    private final OtpChallengeRepository challenges;
    private final RefreshTokenRepository refreshTokens;
    private final AuthCleanupProperties properties;
    private final Clock clock;

    public AuthCleanupJob(OtpChallengeRepository challenges, RefreshTokenRepository refreshTokens,
            AuthCleanupProperties properties, Clock clock) {
        this.challenges = challenges;
        this.refreshTokens = refreshTokens;
        this.properties = properties;
        this.clock = clock;
    }

    @Scheduled(cron = "${ppt.auth.cleanup-cron:0 45 4 * * *}", zone = "UTC")
    @Transactional
    public void run() {
        Instant now = clock.instant();
        int otps = challenges.deleteExpiredBefore(now.minus(properties.otpRetention()));
        int tokens = refreshTokens.deleteExpired(now.minus(properties.refreshTokenRetention()));
        log.info("Auth cleanup: {} OTP challenges, {} refresh tokens deleted", otps, tokens);
    }
}
