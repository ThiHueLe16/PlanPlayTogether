package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;

/** A plan and the caller's membership in it (role/status null when the caller was never a member). */
public record PlanAccessRow(UUID planId, String currency, LocalDate startDate, LocalDate endDate, Instant deletedAt,
        PlanRole role, MemberStatus status) {
}
