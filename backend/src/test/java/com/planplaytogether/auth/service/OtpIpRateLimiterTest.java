package com.planplaytogether.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.planplaytogether.common.error.DomainAssertions;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.security.TokenHasher;
import java.net.InetAddress;
import java.time.Duration;
import org.junit.jupiter.api.Test;

class OtpIpRateLimiterTest {

    private final RedisWindowCounter counter = mock(RedisWindowCounter.class);
    private final OtpProperties properties = mock(OtpProperties.class);
    private final OtpIpRateLimiter limiter = new OtpIpRateLimiter(counter, properties, new TokenHasher());

    @Test
    void withinTheLimitPassesAndOverItIsRateLimitedWithRetryAfter() throws Exception {
        when(properties.ipWindow()).thenReturn(Duration.ofHours(1));
        when(properties.maxRequestsPerIp()).thenReturn(30);
        when(counter.secondsUntilReset(anyString(), any(Duration.class))).thenReturn(1_800L);
        InetAddress client = InetAddress.getByName("198.51.100.7");

        when(counter.increment(anyString(), any(Duration.class))).thenReturn(30L);
        assertThatCode(() -> limiter.acquire(client)).doesNotThrowAnyException();

        when(counter.increment(anyString(), any(Duration.class))).thenReturn(31L);
        DomainAssertions.assertDomainError(() -> limiter.acquire(client), ErrorCode.RATE_LIMITED)
                .satisfies(e -> assertThat(((DomainException) e).details().get(DomainException.RETRY_AFTER_SECONDS))
                        .isEqualTo(1_800L));
    }

    @Test
    void theKeyDoesNotSpellOutTheAddress() throws Exception {
        assertThat(limiter.key(InetAddress.getByName("198.51.100.7")))
                .startsWith(OtpIpRateLimiter.KEY_PREFIX)
                .doesNotContain("198.51.100.7")
                .doesNotContain("c6336407");   // its hex form
    }

    @Test
    void anIpv4MappedIpv6AddressCountsAsTheIpv4Address() throws Exception {
        assertThat(OtpIpRateLimiter.bucket(InetAddress.getByName("::ffff:198.51.100.7")))
                .isEqualTo(OtpIpRateLimiter.bucket(InetAddress.getByName("198.51.100.7")));
    }

    @Test
    void ipv6CountsPerSlash64() throws Exception {
        assertThat(OtpIpRateLimiter.bucket(InetAddress.getByName("2001:db8:1:2::1")))
                .isEqualTo(OtpIpRateLimiter.bucket(InetAddress.getByName("2001:db8:1:2:ffff::9")));
        assertThat(OtpIpRateLimiter.bucket(InetAddress.getByName("2001:db8:1:2::1")))
                .isNotEqualTo(OtpIpRateLimiter.bucket(InetAddress.getByName("2001:db8:1:3::1")));
    }

    @Test
    void ipv4CountsPerAddress() throws Exception {
        assertThat(OtpIpRateLimiter.bucket(InetAddress.getByName("198.51.100.7")))
                .isNotEqualTo(OtpIpRateLimiter.bucket(InetAddress.getByName("198.51.100.8")))
                .hasSize(4);
    }
}
