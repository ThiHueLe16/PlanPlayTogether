package com.planplaytogether.auth.service;

import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.util.Map;
import org.springframework.stereotype.Component;

/**
 * Limits code sends per identifier: at most {@code ppt.otp.max-sends-per-window} per {@code ppt.otp.send-window},
 * keyed by a hash of channel + identifier so raw emails/phones are not stored in Redis.
 * Over the limit → {@code 429 RATE_LIMITED} with {@code Retry-After}.
 */
@Component
public class OtpSendRateLimiter {

    private static final String KEY_PREFIX = "ppt:otp-sends:";

    private final RedisWindowCounter counter;
    private final OtpProperties properties;
    private final TokenHasher hasher;

    public OtpSendRateLimiter(RedisWindowCounter counter, OtpProperties properties, TokenHasher hasher) {
        this.counter = counter;
        this.properties = properties;
        this.hasher = hasher;
    }

    /** Counts one send; throws {@code RATE_LIMITED} if this send is over the limit. */
    public void acquire(OtpChannel channel, String identifier) {
        String key = key(channel, identifier);
        if (counter.increment(key, properties.sendWindow()) > properties.maxSendsPerWindow()) {
            throw new DomainException(ErrorCode.RATE_LIMITED, "Too many codes requested. Please wait and try again.",
                    Map.of(DomainException.RETRY_AFTER_SECONDS, counter.secondsUntilReset(key, properties.sendWindow())));
        }
    }

    /** Seconds until another code may be sent for this identifier (0 = now). */
    public long secondsUntilNextSend(OtpChannel channel, String identifier) {
        String key = key(channel, identifier);
        return counter.current(key) < properties.maxSendsPerWindow()
                ? 0
                : counter.secondsUntilReset(key, properties.sendWindow());
    }

    /** The Redis key for this identifier (visible for tests). */
    String key(OtpChannel channel, String identifier) {
        return KEY_PREFIX + hasher.sha256Hex(channel.name() + ':' + identifier);
    }
}
