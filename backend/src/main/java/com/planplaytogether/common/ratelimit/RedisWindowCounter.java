package com.planplaytogether.common.ratelimit;

import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Fixed-window counters in Redis, shared by every limit (OTP sends and failures, client IPs, the SMS budget, chat
 * messages, invite guessing). INCR and EXPIRE run in one Lua script, so a key can never be left without a TTL (which
 * would block someone forever); a key found without TTL gets one again, also when only read through {@link #state}.
 * Redis errors are thrown as Spring's {@code DataAccessException}: each limit decides itself whether to fail closed
 * (auth) or open (chat, invites).
 */
@Component
public class RedisWindowCounter {

    private static final RedisScript<Long> INCREMENT = new DefaultRedisScript<>("""
            local n = redis.call('INCR', KEYS[1])
            if redis.call('TTL', KEYS[1]) < 0 then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
            return n""", Long.class);
    /** {count, ttl} read together; a counter that lost its TTL gets the window again. */
    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> STATE = new DefaultRedisScript<>("""
            local n = redis.call('GET', KEYS[1])
            local ttl = redis.call('TTL', KEYS[1])
            if n and ttl == -1 then redis.call('EXPIRE', KEYS[1], ARGV[1]); ttl = tonumber(ARGV[1]) end
            return {n, ttl}""", List.class);

    private final StringRedisTemplate redis;

    public RedisWindowCounter(StringRedisTemplate redis) {
        this.redis = redis;
    }

    /** Adds one to the counter and returns the new count; the window starts with the first increment. */
    public long increment(String key, Duration window) {
        Long count = redis.execute(INCREMENT, List.of(key), Long.toString(window.toSeconds()));
        return count == null ? 0 : count;
    }

    public long current(String key) {
        String value = redis.opsForValue().get(key);
        return value == null ? 0 : Long.parseLong(value);
    }

    /**
     * Seconds until the counter resets, at least 1 (Redis reports 0 in the key's last second, and a {@code Retry-After}
     * of 0 invites an instant retry); the full window if Redis reports no TTL.
     */
    public long secondsUntilReset(String key, Duration window) {
        Long ttl = redis.getExpire(key, TimeUnit.SECONDS);
        return ttl == null || ttl < 0 ? window.toSeconds() : Math.max(1, ttl);
    }

    /** The count and the seconds left, read in one step without counting. */
    public WindowState state(String key, Duration window) {
        List<?> state = redis.execute(STATE, List.of(key), Long.toString(window.toSeconds()));
        if (state == null) {
            return new WindowState(0, WindowState.EXPIRED);
        }
        long count = state.get(0) == null ? 0 : Long.parseLong(state.get(0).toString());
        long ttl = ((Number) state.get(1)).longValue();
        return new WindowState(count, ttl);
    }
}
