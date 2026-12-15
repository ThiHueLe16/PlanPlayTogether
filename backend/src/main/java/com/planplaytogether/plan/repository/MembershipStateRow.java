package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.domain.MemberStatus;
import java.time.Instant;

/** A user's membership status in one plan and, unless ACTIVE, when they left or were removed. */
public record MembershipStateRow(MemberStatus status, Instant leftAt) {

    public boolean isActive() {
        return status == MemberStatus.ACTIVE;
    }
}
