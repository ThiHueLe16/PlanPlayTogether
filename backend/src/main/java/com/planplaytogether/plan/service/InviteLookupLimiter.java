package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.script.DefaultRedisScript;
import org.springframework.data.redis.core.script.RedisScript;
import org.springframework.stereotype.Component;

/**
 * Slows join-code and invite-token guessing: lookups of an unknown code or token count per user in a fixed Redis
 * window ({@code ppt.plans.invite-lookup-failures} per {@code invite-lookup-window}); past that, every preview and
 * accept answers {@code 429 RATE_LIMITED} until the window ends. Real invites — also expired or revoked ones — do not
 * count, so normal use never hits the limit. Requests running in parallel can overshoot by their number before the
 * counter blocks; against 31^8 join codes that does not matter. Redis being down disables the limit, not invites
 * (fail-open on purpose, unlike the auth limits, which fail closed: a lost guessing limit costs far less than a lost
 * OTP limit).
 */
@Component
public class InviteLookupLimiter {

    private static final Logger log = LoggerFactory.getLogger(InviteLookupLimiter.class);
    private static final RedisScript<Long> INCREMENT = new DefaultRedisScript<>("""
            local n = redis.call('INCR', KEYS[1])
            if redis.call('TTL', KEYS[1]) < 0 then redis.call('EXPIRE', KEYS[1], ARGV[1]) end
            return n""", Long.class);
    /** {count, ttl} read together; a counter that lost its TTL gets the window again, so nobody is locked out forever. */
    @SuppressWarnings("rawtypes")
    private static final RedisScript<List> STATE = new DefaultRedisScript<>("""
            local n = redis.call('GET', KEYS[1])
            local ttl = redis.call('TTL', KEYS[1])
            if n and ttl == -1 then redis.call('EXPIRE', KEYS[1], ARGV[1]); ttl = tonumber(ARGV[1]) end
            return {n, ttl}""", List.class);

    private final StringRedisTemplate redis;
    private final PlanProperties properties;

    public InviteLookupLimiter(StringRedisTemplate redis, PlanProperties properties) {
        this.redis = redis;
        this.properties = properties;
    }

    /** Before a lookup: {@code 429 RATE_LIMITED} with {@code retryAfterSeconds} once the user used up the failures. */
    public void check(UUID userId) {
        String key = key(userId);
        try {
            List<?> state = redis.execute(STATE, List.of(key), Long.toString(properties.inviteLookupWindow().toSeconds()));
            long count = state == null || state.get(0) == null ? 0 : Long.parseLong(state.get(0).toString());
            long ttl = state == null ? -2 : ((Number) state.get(1)).longValue();
            if (count >= properties.inviteLookupFailures() && ttl != -2) {   // -2: the window just ended
                long retryAfter = ttl > 0 ? ttl : properties.inviteLookupWindow().toSeconds();
                throw new DomainException(ErrorCode.RATE_LIMITED,
                        "Too many invite codes that don't exist. Check the code and try again later.",
                        Map.of(DomainException.RETRY_AFTER_SECONDS, retryAfter));
            }
        } catch (DataAccessException ex) {
            log.warn("Invite lookup limit unavailable: {}", ex.getMessage());
        }
    }

    /** After a lookup found no invite. */
    public void recordFailure(UUID userId) {
        try {
            redis.execute(INCREMENT, List.of(key(userId)), Long.toString(properties.inviteLookupWindow().toSeconds()));
        } catch (DataAccessException ex) {
            log.warn("Invite lookup limit unavailable: {}", ex.getMessage());
        }
    }

    private static String key(UUID userId) {
        return "plans:invite-lookup-failures:" + userId;
    }
}
