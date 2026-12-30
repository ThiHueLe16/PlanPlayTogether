package com.planplaytogether.notification.service;

import com.planplaytogether.notification.repository.PushDedupeRepository;
import java.time.Clock;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** Daily ({@code ppt.push.dedupe-cleanup-cron}, UTC): forgets dedupe keys older than {@code dedupe-retention}. */
@Component
public class PushDedupeCleanupJob {

    private static final Logger log = LoggerFactory.getLogger(PushDedupeCleanupJob.class);

    private final PushDedupeRepository dedupe;
    private final PushProperties properties;
    private final Clock clock;

    public PushDedupeCleanupJob(PushDedupeRepository dedupe, PushProperties properties, Clock clock) {
        this.dedupe = dedupe;
        this.properties = properties;
        this.clock = clock;
    }

    @Scheduled(cron = "${ppt.push.dedupe-cleanup-cron:0 20 4 * * *}", zone = "UTC")
    public void run() {
        int deleted = dedupe.deleteBefore(clock.instant().minus(properties.dedupeRetention()));
        log.info("Push dedupe cleanup: {} keys deleted", deleted);
    }
}
