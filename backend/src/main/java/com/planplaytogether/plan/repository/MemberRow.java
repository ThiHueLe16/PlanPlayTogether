package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import java.time.Instant;
import java.util.UUID;

/** One membership row for the member list; {@code addedBy} is set only for guests. */
public record MemberRow(UUID userId, PlanRole role, MemberStatus status, Instant joinedAt, Instant leftAt,
        UUID addedBy) {
}
