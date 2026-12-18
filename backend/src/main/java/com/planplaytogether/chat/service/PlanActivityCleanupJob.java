package com.planplaytogether.chat.service;

import com.planplaytogether.chat.repository.PlanActivityRepository;
import java.time.Clock;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * Daily ({@code ppt.chat.activity-cleanup-cron}, UTC): deletes {@code plan_activity} rows older than
 * {@code activity-retention}. Such old changes stop counting as new — the badges stay cheap to count. Idempotent.
 */
@Component
public class PlanActivityCleanupJob {

    private static final Logger log = LoggerFactory.getLogger(PlanActivityCleanupJob.class);

    private final PlanActivityRepository activity;
    private final ChatProperties properties;
    private final Clock clock;

    public PlanActivityCleanupJob(PlanActivityRepository activity, ChatProperties properties, Clock clock) {
        this.activity = activity;
        this.properties = properties;
        this.clock = clock;
    }

    @Scheduled(cron = "${ppt.chat.activity-cleanup-cron:0 15 4 * * *}", zone = "UTC")
    public void run() {
        int deleted = activity.deleteBefore(clock.instant().minus(properties.activityRetention()));
        log.info("Plan activity cleanup: {} rows deleted", deleted);
    }
}
