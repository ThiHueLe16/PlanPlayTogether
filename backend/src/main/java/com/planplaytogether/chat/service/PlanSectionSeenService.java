package com.planplaytogether.chat.service;

import com.planplaytogether.chat.domain.PlanSection;
import com.planplaytogether.chat.repository.PlanActivityRepository;
import com.planplaytogether.plan.PlanAccessGuard;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** {@code PUT /plans/{id}/seen/{section}}: the member opened the section, so its badge clears. */
@Service
public class PlanSectionSeenService {

    private final PlanAccessGuard access;
    private final PlanActivityRepository activity;

    public PlanSectionSeenService(PlanAccessGuard access, PlanActivityRepository activity) {
        this.access = access;
        this.activity = activity;
    }

    @Transactional
    public void markSeen(UUID planId, UUID userId, PlanSection section) {
        access.requireActiveMember(planId, userId);
        activity.markSeen(planId, userId, section);
    }
}
