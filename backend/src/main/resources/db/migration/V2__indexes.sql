-- Indexes for the access patterns in docs/implementation-plan.md §3a.
-- Partial indexes on "deleted_at IS NULL" keep soft-deleted rows out of hot query paths.

-- auth: latest challenge per identifier (rate limiting, verify), cleanup of expired rows
CREATE INDEX otp_challenges_identifier_idx ON otp_challenges (identifier, created_at DESC);
CREATE INDEX otp_challenges_expires_idx    ON otp_challenges (expires_at);
CREATE INDEX refresh_tokens_user_idx       ON refresh_tokens (user_id);
CREATE INDEX refresh_tokens_family_idx     ON refresh_tokens (family_id);

-- media
CREATE INDEX media_objects_owner_idx ON media_objects (owner_id);
CREATE INDEX media_objects_plan_idx  ON media_objects (plan_id) WHERE plan_id IS NOT NULL;   -- purge job

-- plan: "my active plans" (dashboard), invites per plan, purge job
CREATE INDEX plan_members_user_active_idx ON plan_members (user_id, joined_at DESC, plan_id) WHERE status = 'ACTIVE';
CREATE UNIQUE INDEX plan_members_one_active_owner_idx ON plan_members (plan_id) WHERE role = 'OWNER' AND status = 'ACTIVE';
CREATE INDEX plan_invites_plan_idx ON plan_invites (plan_id);
CREATE INDEX plans_purge_idx ON plans (purge_after) WHERE deleted_at IS NOT NULL;
CREATE INDEX plans_deleted_by_idx ON plans (deleted_by, deleted_at DESC) WHERE deleted_at IS NOT NULL;  -- GET /plans/deleted

-- itinerary: whole plan in day/time order; attendees and photos per event
CREATE INDEX itinerary_events_plan_day_idx ON itinerary_events (plan_id, day_date, start_time) WHERE deleted_at IS NULL;
CREATE INDEX event_attendees_user_idx ON event_attendees (user_id);
CREATE INDEX event_photos_event_idx   ON event_photos (event_id, created_at);

-- chat: keyset pagination (newest first)
CREATE INDEX chat_messages_plan_keyset_idx ON chat_messages (plan_id, created_at DESC, id DESC);

-- expense: list per plan (keyset), per event, balance aggregate, settlements
CREATE INDEX expenses_plan_keyset_idx ON expenses (plan_id, created_at DESC, id DESC) WHERE deleted_at IS NULL;
CREATE INDEX expenses_event_idx       ON expenses (event_id) WHERE deleted_at IS NULL AND event_id IS NOT NULL;
-- Covers: SELECT user_id, paid_by, SUM(share_minor) ... WHERE plan_id = ? GROUP BY user_id, paid_by
CREATE INDEX expense_splits_balance_idx ON expense_splits (plan_id, user_id, paid_by) INCLUDE (share_minor, expense_id);
CREATE INDEX settlements_plan_status_idx ON settlements (plan_id, status) INCLUDE (from_user, to_user, amount_minor);
CREATE INDEX settlements_pending_creditor_idx ON settlements (to_user, created_at DESC) WHERE status = 'PENDING_CONFIRMATION';
-- At most one PENDING settlement per pair (either direction). Stops a double tap / two devices from both
-- passing the "amount <= open balance" check and overpaying. Violation maps to 409 SETTLEMENT_ALREADY_PENDING.
CREATE UNIQUE INDEX settlements_one_pending_per_pair_idx
    ON settlements (plan_id, LEAST(from_user, to_user), GREATEST(from_user, to_user))
    WHERE status = 'PENDING_CONFIRMATION';

-- idempotency key expiry job
CREATE INDEX idempotency_keys_created_idx ON idempotency_keys (created_at);
