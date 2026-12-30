package com.planplaytogether.auth.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.security.TokenHasher;
import java.net.Inet6Address;
import java.net.InetAddress;
import java.util.Arrays;
import java.util.HexFormat;
import java.util.Map;
import org.springframework.stereotype.Component;

/**
 * Limits code requests per client address, for every channel: at most {@code ppt.otp.max-requests-per-ip} per
 * {@code ppt.otp.ip-window}. The per-identifier limit alone lets one client cycle through phone numbers (SMS pumping)
 * or mailboxes; this stops it. IPv6 counts per /64, the block one subscriber usually gets, so rotating addresses
 * inside it doesn't help. The key is an unsalted hash, so addresses are not readable at a glance in Redis (pseudonymous, not anonymous: the IPv4 space can be hashed through). Generous on purpose, because
 * mobile carriers put many people behind one address. Over the limit → {@code 429 RATE_LIMITED} with
 * {@code Retry-After}. Like the other auth limits it fails closed when Redis is down.
 */
@Component
public class OtpIpRateLimiter {

    static final String KEY_PREFIX = "ppt:otp-requests-ip:";

    private final RedisWindowCounter counter;
    private final OtpProperties properties;
    private final TokenHasher hasher;

    public OtpIpRateLimiter(RedisWindowCounter counter, OtpProperties properties, TokenHasher hasher) {
        this.counter = counter;
        this.properties = properties;
        this.hasher = hasher;
    }

    /** Counts one code request from {@code client}; throws {@code RATE_LIMITED} if it is over the limit. */
    public void acquire(InetAddress client) {
        String key = key(client);
        if (counter.increment(key, properties.ipWindow()) > properties.maxRequestsPerIp()) {
            throw new DomainException(ErrorCode.RATE_LIMITED,
                    "Too many sign-in codes were requested from your network. Please wait and try again.",
                    Map.of(DomainException.RETRY_AFTER_SECONDS, counter.secondsUntilReset(key, properties.ipWindow())));
        }
    }

    /** The Redis key for this address (visible for tests). */
    String key(InetAddress client) {
        return KEY_PREFIX + hasher.sha256Hex(HexFormat.of().formatHex(bucket(client)));
    }

    /** IPv4: the address; IPv6: its /64 prefix. */
    static byte[] bucket(InetAddress client) {
        byte[] bytes = client.getAddress();
        return client instanceof Inet6Address ? Arrays.copyOf(bytes, 8) : bytes;
    }
}
