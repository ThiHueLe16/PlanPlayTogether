package com.planplaytogether.plan.repository;

import java.util.UUID;

/** A soft-deleted plan whose restore window has ended, locked for purging. */
public record DuePlan(UUID id, UUID deletedBy) {
}
