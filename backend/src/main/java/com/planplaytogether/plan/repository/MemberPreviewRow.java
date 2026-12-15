package com.planplaytogether.plan.repository;

import java.util.UUID;

/** One of the first four ACTIVE members of a plan, with the plan's ACTIVE member count (native projection). */
public interface MemberPreviewRow {

    UUID getPlanId();

    UUID getUserId();

    long getMemberCount();
}
