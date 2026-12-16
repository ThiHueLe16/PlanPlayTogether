package com.planplaytogether.fx.service;

import com.planplaytogether.common.money.FxRate;
import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataAccessException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.stereotype.Component;

/**
 * Suggested rates in Redis, key {@code fx:rate:<FROM>:<TO>}, value {@code <rate>|<source>|<asOfMillis>} or
 * {@code -} for "no rate". Redis being down is never an error: a failed read is a miss, a failed write is skipped.
 */
@Component
public class FxRateCache {

    private static final Logger log = LoggerFactory.getLogger(FxRateCache.class);
    private static final String NONE = "-";

    private final StringRedisTemplate redis;

    public FxRateCache(StringRedisTemplate redis) {
        this.redis = redis;
    }

    public Optional<CachedSuggestion> get(String from, String to) {
        String value;
        try {
            value = redis.opsForValue().get(key(from, to));
        } catch (DataAccessException ex) {
            log.warn("FX cache read failed: {}", ex.getMessage());
            return Optional.empty();
        }
        if (value == null) {
            return Optional.empty();
        }
        if (NONE.equals(value)) {
            return Optional.of(new CachedSuggestion(null));
        }
        String[] parts = value.split("\\|", 3);
        if (parts.length != 3) {
            return Optional.empty();
        }
        try {
            Instant asOf = Instant.ofEpochMilli(Long.parseLong(parts[2]));
            return Optional.of(new CachedSuggestion(new SuggestedRate(from, to,
                    FxRate.suggested(new BigDecimal(parts[0]), asOf), parts[1])));
        } catch (RuntimeException ex) {   // unreadable entry (format change) → ask the provider again
            return Optional.empty();
        }
    }

    /** {@code rate} null = remember that there is no rate. */
    public void put(String from, String to, SuggestedRate rate, Duration ttl) {
        try {
            redis.opsForValue().set(key(from, to), encode(rate), ttl);
        } catch (DataAccessException ex) {
            log.warn("FX cache write failed: {}", ex.getMessage());
        }
    }

    /** Like {@link #put}, but only if nothing is cached ({@code SET NX}): a failure marker never replaces a rate. */
    public void putIfAbsent(String from, String to, SuggestedRate rate, Duration ttl) {
        try {
            redis.opsForValue().setIfAbsent(key(from, to), encode(rate), ttl);
        } catch (DataAccessException ex) {
            log.warn("FX cache write failed: {}", ex.getMessage());
        }
    }

    private static String encode(SuggestedRate rate) {
        return rate == null ? NONE
                : rate.rate().toDecimalString() + "|" + rate.provider() + "|" + rate.rate().asOf().toEpochMilli();
    }

    private static String key(String from, String to) {
        return "fx:rate:" + from + ":" + to;
    }
}
