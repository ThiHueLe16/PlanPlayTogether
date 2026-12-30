package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.ratelimit.WindowState;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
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

    private final RedisWindowCounter counter;
    private final PlanProperties properties;

    public InviteLookupLimiter(RedisWindowCounter counter, PlanProperties properties) {
        this.counter = counter;
        this.properties = properties;
    }

    /** Before a lookup: {@code 429 RATE_LIMITED} with {@code retryAfterSeconds} once the user used up the failures. */
    public void check(UUID userId) {
        String key = key(userId);
        try {
            WindowState state = counter.state(key, properties.inviteLookupWindow());
            if (state.count() >= properties.inviteLookupFailures() && !state.expired()) {   // expired: the window just ended
                long retryAfter = state.ttlSeconds() > 0 ? state.ttlSeconds() : properties.inviteLookupWindow().toSeconds();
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
            counter.increment(key(userId), properties.inviteLookupWindow());
        } catch (DataAccessException ex) {
            log.warn("Invite lookup limit unavailable: {}", ex.getMessage());
        }
    }

    private static String key(UUID userId) {
        return "plans:invite-lookup-failures:" + userId;
    }
}
