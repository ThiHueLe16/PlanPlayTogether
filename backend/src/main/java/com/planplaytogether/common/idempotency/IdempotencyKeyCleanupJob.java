package com.planplaytogether.common.idempotency;

import java.time.Clock;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/** Deletes idempotency keys past the 24 h replay window, daily ({@code ppt.idempotency.cleanup-cron}, UTC). */
@Component
public class IdempotencyKeyCleanupJob {

    private final IdempotencyKeyRepository keys;
    private final Clock clock;

    public IdempotencyKeyCleanupJob(IdempotencyKeyRepository keys, Clock clock) {
        this.keys = keys;
        this.clock = clock;
    }

    @Scheduled(cron = "${ppt.idempotency.cleanup-cron:0 15 4 * * *}", zone = "UTC")
    @Transactional
    public void run() {
        keys.deleteCreatedBefore(clock.instant().minus(IdempotencyFilter.REPLAY_WINDOW));
    }
}
