package com.planplaytogether.notification.domain;

import java.time.Duration;
import java.time.Instant;

/** The provider's answer for one device. */
public sealed interface PushResult {

    /** Accepted for delivery. */
    record Sent() implements PushResult {
    }

    /** Try again later; {@code retryAfter} is the provider's wish, or {@code null} for the usual backoff. */
    record Retry(Duration retryAfter) implements PushResult {
    }

    /**
     * The token is no longer valid since {@code at} (app removed, notifications reset, a bad token): the device is
     * forgotten unless it registered again after that.
     */
    record Unregistered(Instant at) implements PushResult {
    }

    /** This notification can't be sent (too large, wrong topic): dropped, never retried. */
    record Rejected(String reason) implements PushResult {
    }

    /** Our credentials are refused: nothing can be sent now — the run stops without using up attempts. */
    record ProviderFailure(String reason) implements PushResult {
    }

    PushResult SENT = new Sent();
}
