package com.planplaytogether.notification.service;

import com.planplaytogether.notification.repository.PlanPushMuteRepository;
import com.planplaytogether.plan.PlanAccessGuard;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/** {@code GET/PUT /plans/{id}/notifications}: whether I get pushes for this plan. */
@Service
public class PlanNotificationService {

    private final PlanAccessGuard access;
    private final PlanPushMuteRepository mutes;

    public PlanNotificationService(PlanAccessGuard access, PlanPushMuteRepository mutes) {
        this.access = access;
        this.mutes = mutes;
    }

    @Transactional(readOnly = true)
    public boolean isMuted(UUID planId, UUID userId) {
        access.requireActiveMember(planId, userId);
        return mutes.isMuted(planId, userId);
    }

    @Transactional
    public boolean setMuted(UUID planId, UUID userId, boolean muted) {
        access.requireActiveMember(planId, userId);
        mutes.setMuted(planId, userId, muted);
        return muted;
    }
}
