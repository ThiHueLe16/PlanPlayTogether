package com.planplaytogether.common.ratelimit;

/**
 * A window counter as read by {@link RedisWindowCounter#state}: its count and Redis' TTL in seconds
 * ({@link #EXPIRED} when the window ended or never started).
 */
public record WindowState(long count, long ttlSeconds) {

    /** Redis' TTL for a key that doesn't exist. */
    public static final long EXPIRED = -2;

    public boolean expired() {
        return ttlSeconds == EXPIRED;
    }
}
