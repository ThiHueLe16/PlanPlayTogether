package com.planplaytogether.auth.service;

import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.util.Map;
import org.springframework.stereotype.Component;

/**
 * Caps wrong codes per identifier <em>across all its challenges</em>: at most
 * {@code ppt.otp.max-failed-verifies-per-window} per {@code ppt.otp.failed-verify-window}. Without it an attacker
 * who requests codes for someone else's identifier gets 5 guesses per challenge, every send window, forever.
 * Magic links are not affected (their tokens cannot be guessed), so email users can still sign in.
 */
@Component
public class OtpFailureLimiter {

    private static final String KEY_PREFIX = "ppt:otp-failures:";

    private final RedisWindowCounter counter;
    private final OtpProperties properties;
    private final TokenHasher hasher;

    public OtpFailureLimiter(RedisWindowCounter counter, OtpProperties properties, TokenHasher hasher) {
        this.counter = counter;
        this.properties = properties;
        this.hasher = hasher;
    }

    /** Throws {@code OTP_TOO_MANY_ATTEMPTS} while the identifier is locked. */
    public void checkNotLocked(OtpChannel channel, String identifier) {
        String key = key(channel, identifier);
        if (counter.current(key) >= properties.maxFailedVerifiesPerWindow()) {
            throw new DomainException(ErrorCode.OTP_TOO_MANY_ATTEMPTS,
                    "Too many wrong codes. Please wait before trying again.",
                    Map.of(DomainException.RETRY_AFTER_SECONDS,
                            counter.secondsUntilReset(key, properties.failedVerifyWindow())));
        }
    }

    public void recordFailure(OtpChannel channel, String identifier) {
        counter.increment(key(channel, identifier), properties.failedVerifyWindow());
    }

    private String key(OtpChannel channel, String identifier) {
        return KEY_PREFIX + hasher.sha256Hex(channel.name() + ':' + identifier);
    }
}
