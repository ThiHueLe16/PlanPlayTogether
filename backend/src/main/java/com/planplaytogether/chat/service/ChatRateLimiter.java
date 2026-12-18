package com.planplaytogether.chat.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import java.time.Duration;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

/**
 * Chat limits in Redis: messages per user and minute ({@link RedisWindowCounter}) and one typing
 * signal per user, plan and interval ({@code SET NX PX}). Redis being down disables the limits instead of chat.
 */
@Component
public class ChatRateLimiter {

    private static final Logger log = LoggerFactory.getLogger(ChatRateLimiter.class);
    private static final Duration MESSAGE_WINDOW = Duration.ofMinutes(1);

    private final RedisWindowCounter counter;
    private final StringRedisTemplate redis;
    private final ChatProperties properties;

    public ChatRateLimiter(RedisWindowCounter counter, StringRedisTemplate redis, ChatProperties properties) {
        this.counter = counter;
        this.redis = redis;
        this.properties = properties;
    }

    /** Counts one message; over the limit → {@code 429 RATE_LIMITED} with {@code retryAfterSeconds}. */
    public void acquireMessage(UUID userId) {
        String key = "chat:messages:" + userId;
        try {
            if (counter.increment(key, MESSAGE_WINDOW) > properties.messagesPerMinute()) {
                long retryAfter = Math.max(1, counter.secondsUntilReset(key, MESSAGE_WINDOW));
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
