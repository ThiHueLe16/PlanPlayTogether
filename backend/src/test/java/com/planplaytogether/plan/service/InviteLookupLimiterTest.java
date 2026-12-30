package com.planplaytogether.plan.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyList;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.when;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.DomainAssertions;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import java.time.Duration;
import java.util.Arrays;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.RedisScript;

class InviteLookupLimiterTest {

    private final StringRedisTemplate redis = mock(StringRedisTemplate.class);
    private final InviteLookupLimiter limiter = new InviteLookupLimiter(new RedisWindowCounter(redis), new PlanProperties(Duration.ofDays(30),
            "https://ppt.app/i", 200, Duration.ofDays(90), 20, Duration.ofHours(1)));
    private final UUID user = UUID.randomUUID();

    @SuppressWarnings("unchecked")
    private void state(Object count, long ttl) {
        when(redis.execute(any(RedisScript.class), anyList(), anyString())).thenReturn(Arrays.asList(count, ttl));
    }

    @Test
    void belowTheLimitPasses() {
        state("19", 600);
        assertThatCode(() -> limiter.check(user)).doesNotThrowAnyException();
        state(null, -2);
        assertThatCode(() -> limiter.check(user)).doesNotThrowAnyException();
    }

    @Test
    void atTheLimitAnswers429WithTheRemainingWindow() {
        state("20", 600);
        DomainAssertions.assertDomainError(() -> limiter.check(user), ErrorCode.RATE_LIMITED)
                .satisfies(e -> assertThat(((DomainException) e).details().get(DomainException.RETRY_AFTER_SECONDS))
                        .isEqualTo(600L));
    }

    @Test
    void aWindowThatJustEndedDoesNotBlock() {
        state("20", -2);
        assertThatCode(() -> limiter.check(user)).doesNotThrowAnyException();
    }

    @Test
    @SuppressWarnings("unchecked")
    void redisDownDisablesTheLimit() {
        when(redis.execute(any(RedisScript.class), anyList(), anyString()))
                .thenThrow(new RedisConnectionFailureException("down"));
        assertThatCode(() -> limiter.check(user)).doesNotThrowAnyException();
        assertThatCode(() -> limiter.recordFailure(user)).doesNotThrowAnyException();
    }
}
