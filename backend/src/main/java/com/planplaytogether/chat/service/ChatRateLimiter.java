package com.planplaytogether.chat.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.TimeUnit;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Chat limits in Redis: messages per user and minute (fixed window; INCR + EXPIRE in one script) and one typing
 * signal per user, plan and interval ({@code SET NX PX}). Redis being down disables the limits instead of chat.
 */
@Component
public class ChatRateLimiter {

    private static final Logger log = LoggerFactory.getLogger(ChatRateLimiter.class);
    private static final Duration MESSAGE_WINDOW = Duration.ofMinutes(1);
    private static final RedisScript<Long> INCREMENT = new DefaultRedisScript<>("""
            local n = redis.call('INCR', KEYS[1])
            if redis.call('TTL', KEYS[1]) < 0 then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
            return n""", Long.class);

    private final StringRedisTemplate redis;
    private final ChatProperties properties;

    public ChatRateLimiter(StringRedisTemplate redis, ChatProperties properties) {
        this.redis = redis;
        this.properties = properties;
    }

    /** Counts one message; over the limit → {@code 429 RATE_LIMITED} with {@code retryAfterSeconds}. */
    public void acquireMessage(UUID userId) {
        String key = "chat:messages:" + userId;
        try {
            Long count = redis.execute(INCREMENT, List.of(key), Long.toString(MESSAGE_WINDOW.toSeconds()));
            if (count != null && count > properties.messagesPerMinute()) {
                Long ttl = redis.getExpire(key, TimeUnit.SECONDS);
                long retryAfter = ttl == null || ttl < 1 ? MESSAGE_WINDOW.toSeconds() : ttl;
                throw new DomainException(ErrorCode.RATE_LIMITED, "You're sending messages too fast. Wait a moment.",
                        Map.of(DomainException.RETRY_AFTER_SECONDS, retryAfter));
            }
        } catch (DataAccessException ex) {
            log.warn("Chat rate limit unavailable: {}", ex.getMessage());
        }
    }

    /** True at most once per {@code typing-interval} for this user and plan; extra signals are dropped. */
    public boolean allowTyping(UUID userId, UUID planId) {
        try {
            return Boolean.TRUE.equals(redis.opsForValue()
                    .setIfAbsent("chat:typing:" + planId + ":" + userId, "1", properties.typingInterval()));
        } catch (DataAccessException ex) {
            log.warn("Chat typing throttle unavailable: {}", ex.getMessage());
            return true;
        }
    }
}
