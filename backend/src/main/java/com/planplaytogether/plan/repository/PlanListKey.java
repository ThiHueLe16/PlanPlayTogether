package com.planplaytogether.plan.repository;

import java.util.Objects;
import java.util.UUID;

/**
 * A row's position in a date-ordered plan list: every sort is turned into the ascending tuple
 * {@code (group, key1, key2, id)} so one keyset comparison pages through it.
 */
public record PlanListKey(int group, long key1, long key2, UUID id) {

    public PlanListKey {
        Objects.requireNonNull(id, "id");
    }
}
