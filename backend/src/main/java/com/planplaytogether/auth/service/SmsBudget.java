package com.planplaytogether.auth.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.ratelimit.WindowState;
import java.time.Duration;
import java.util.Map;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Component;

/**
 * The global budget of sign-in SMS: at most {@code ppt.sms.max-sends-per-hour} for everybody together, in a fixed
 * hourly window. Whatever an attacker gets past the per-number and per-address limits, the provider bill stays
 * bounded. Past the budget, SMS sign-in answers {@code 503 SMS_UNAVAILABLE} with {@code Retry-After} until the window
 * ends, and the app offers email (which the budget doesn't touch). The first refusal of a window is logged as a
 * warning (without any number) so operations notice. Fails closed when Redis is down, like the other auth limits.
 * It counts every send attempt, also those the provider then refuses for the recipient: it caps provider calls. A
 * fixed window lets up to twice the budget through around a window boundary; the bill stays bounded all the same.
 */
@Component
public class SmsBudget {

    /** One key for everybody (visible for tests). */
    static final String KEY = "ppt:sms-sends:global";
    static final Duration WINDOW = Duration.ofHours(1);

    private static final Logger log = LoggerFactory.getLogger(SmsBudget.class);

    private final RedisWindowCounter counter;
    private final SmsProperties properties;

    public SmsBudget(RedisWindowCounter counter, SmsProperties properties) {
        this.counter = counter;
        this.properties = properties;
    }

    /**
     * Refuses without counting when the budget is already used up: checked before the per-number limit, so a real
     * user retrying during the pause doesn't spend their own sends on it.
     */
    public void checkAvailable() {
        WindowState state = counter.state(KEY, WINDOW);
        if (!state.expired() && state.count() >= properties.maxSendsPerHour()) {
            throw unavailable(Math.max(1, state.ttlSeconds() < 0 ? WINDOW.toSeconds() : state.ttlSeconds()));
        }
    }

    /** Counts one SMS about to be sent; throws {@code SMS_UNAVAILABLE} once the hour's budget is used up. */
    public void acquire() {
        long count = counter.increment(KEY, WINDOW);
        if (count > properties.maxSendsPerHour()) {
            long retryAfter = counter.secondsUntilReset(KEY, WINDOW);
            if (count == properties.maxSendsPerHour() + 1L) {
                log.warn("Hourly SMS budget of {} used up; SMS sign-in is paused for {} s", properties.maxSendsPerHour(),
                        retryAfter);
            }
            throw unavailable(retryAfter);
        }
    }

    private static DomainException unavailable(long retryAfterSeconds) {
        return new DomainException(ErrorCode.SMS_UNAVAILABLE,
                "Sign-in by SMS is busy right now. Try again later or use email.",
                Map.of(DomainException.RETRY_AFTER_SECONDS, retryAfterSeconds));
    }
}
