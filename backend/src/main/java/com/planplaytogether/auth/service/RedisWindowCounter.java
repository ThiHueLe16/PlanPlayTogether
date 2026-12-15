package com.planplaytogether.auth.service;

import java.time.Duration;
import java.util.List;
import java.util.concurrent.TimeUnit;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Fixed-window counters in Redis for the auth limits. INCR and EXPIRE run in one Lua script, so a key can never be
 * left without a TTL (which would block an identifier forever); a key found without TTL gets one again.
 */
@Component
public class RedisWindowCounter {

    private static final RedisScript<Long> INCREMENT = new DefaultRedisScript<>("""
            local n = redis.call('INCR', KEYS[1])
            if redis.call('TTL', KEYS[1]) < 0 then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
            return n""", Long.class);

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

    /** Seconds until the counter resets (the full window if Redis reports no TTL). */
    public long secondsUntilReset(String key, Duration window) {
        Long ttl = redis.getExpire(key, TimeUnit.SECONDS);
        return ttl == null || ttl < 0 ? window.toSeconds() : ttl;
    }
}
