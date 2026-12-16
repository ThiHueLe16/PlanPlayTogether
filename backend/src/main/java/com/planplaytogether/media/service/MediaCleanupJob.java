package com.planplaytogether.media.service;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** Runs {@link MediaCleanupService} on {@code ppt.media.cleanup-cron} (UTC; {@code "-"} disables it, as in tests). */
@Component
public class MediaCleanupJob {

    private final MediaCleanupService cleanup;

    public MediaCleanupJob(MediaCleanupService cleanup) {
        this.cleanup = cleanup;
    }

    @Scheduled(cron = "${ppt.media.cleanup-cron}", zone = "UTC")
    public void run() {
        cleanup.run();
    }
}
