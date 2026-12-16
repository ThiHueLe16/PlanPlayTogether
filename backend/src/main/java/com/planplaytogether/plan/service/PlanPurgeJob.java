package com.planplaytogether.plan.service;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** Runs {@link PlanPurgeService} on {@code ppt.plans.purge-cron} (UTC; {@code "-"} disables it, as in tests). */
@Component
public class PlanPurgeJob {

    private final PlanPurgeService purger;

    public PlanPurgeJob(PlanPurgeService purger) {
        this.purger = purger;
    }

    @Scheduled(cron = "${ppt.plans.purge-cron}", zone = "UTC")
    public void run() {
        purger.purgeDue();
    }
}
