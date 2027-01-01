package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.plan.domain.MemberStatus;
import com.planplaytogether.user.UserSummary;
import java.time.Instant;
import java.util.UUID;

/** One entry of {@code GET /plans/{planId}/members} (§6); {@code addedBy} only for guests. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PlanMemberView(UserSummary user, PlanRole role, MemberStatus status, Instant joinedAt, Instant leftAt,
        UUID addedBy) {
}
