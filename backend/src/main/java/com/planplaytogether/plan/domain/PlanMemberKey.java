package com.planplaytogether.plan.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Embeddable;
import java.util.UUID;

/** Primary key of {@code plan_members}: (plan_id, user_id). */
@Embeddable
public record PlanMemberKey(
        @Column(name = "plan_id", nullable = false) UUID planId,
        @Column(name = "user_id", nullable = false) UUID userId) {
}
