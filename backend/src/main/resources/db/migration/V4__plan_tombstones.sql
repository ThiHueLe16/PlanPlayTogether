-- After PlanPurgeJob hard-deletes a plan, POST /plans/{id}/restore by the user who deleted it must answer
-- 410 PLAN_PURGED instead of 404 (contract §6). The job writes one tombstone per purged plan in the same transaction
-- as the DELETE and removes tombstones older than the retention (ppt.plans.tombstone-retention, 90 days).
-- No FK to plans (the row is gone); deleted_by keeps the FK to users like plans.deleted_by.
CREATE TABLE plan_tombstones (
    plan_id    UUID        PRIMARY KEY,
    deleted_by UUID        NOT NULL REFERENCES users (id),
    purged_at  TIMESTAMPTZ NOT NULL
);

CREATE INDEX plan_tombstones_purged_at_idx ON plan_tombstones (purged_at);
