package com.planplaytogether.chat.service;

import com.planplaytogether.chat.domain.PlanSection;
import com.planplaytogether.chat.repository.PlanActivityRepository;
import java.time.Clock;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Notes a change in the itinerary or expenses for the section badges (also edits and photos, unlike the chat). */
@Component
public class PlanActivityRecorder {

    private final PlanActivityRepository activity;
    private final Clock clock;

    public PlanActivityRecorder(PlanActivityRepository activity, Clock clock) {
        this.activity = activity;
        this.clock = clock;
    }

    public void record(UUID planId, PlanSection section, UUID entityId, UUID actorId) {
        activity.record(planId, section, entityId, actorId, clock.instant());
    }
}
