package com.planplaytogether.notification.service;

import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/** Sends due notifications every few seconds ({@code ppt.push.dispatch-cron}, {@code "-"} turns it off). */
@Component
public class PushDispatchJob {

    private final PushDispatchService dispatch;

    public PushDispatchJob(PushDispatchService dispatch) {
        this.dispatch = dispatch;
    }

    @Scheduled(cron = "${ppt.push.dispatch-cron:*/5 * * * * *}", zone = "UTC")
    public void run() {
        dispatch.dispatchDue();
    }
}
