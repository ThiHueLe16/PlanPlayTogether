-- Push notifications (notification module): devices, per-plan mutes, dedupe keys and the send queue.

-- One row per app install that allowed notifications. The token is the provider's (APNs) device token: needed as is
-- to send, so stored as is — but never logged (it travels in request bodies, never in URLs). A token moves to
-- whoever registers it last (the last sign-in on that device).
CREATE TABLE push_devices (
    token         VARCHAR(200) PRIMARY KEY,
    user_id       UUID         NOT NULL REFERENCES users (id),
    environment   VARCHAR(16)  NOT NULL CHECK (environment IN ('SANDBOX', 'PRODUCTION')),
    registered_at TIMESTAMPTZ  NOT NULL
);
CREATE INDEX push_devices_user_idx ON push_devices (user_id, registered_at);

-- Plans a member muted (no pushes; badges and the chat are unaffected). Kept when leaving and rejoining.
CREATE TABLE plan_push_mutes (
    plan_id UUID NOT NULL REFERENCES plans (id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES users (id),
    PRIMARY KEY (plan_id, user_id)
);

-- Notifications already queued: name-based from the source change and the recipient. Kept ppt.push.dedupe-retention
-- (7 days) so an event replayed after a restart queues nothing twice.
CREATE TABLE push_dedupe (
    key        UUID        PRIMARY KEY,
    created_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX push_dedupe_created_idx ON push_dedupe (created_at);

-- One row per notification and device: a retry goes only to the devices that didn't get it. Claimed with a lease
-- (next_attempt_at moved ahead), sent outside any transaction, then deleted or rescheduled.
CREATE TABLE push_outbox (
    id              BIGSERIAL    PRIMARY KEY,
    notification_id UUID         NOT NULL,   -- the dedupe key; the provider's collapse id
    token           VARCHAR(200) NOT NULL REFERENCES push_devices (token) ON DELETE CASCADE,
    user_id         UUID         NOT NULL REFERENCES users (id),
    plan_id         UUID         NOT NULL REFERENCES plans (id) ON DELETE CASCADE,
    title           VARCHAR(200) NOT NULL,
    body            VARCHAR(500) NOT NULL,
    target_type     VARCHAR(16)  NOT NULL CHECK (target_type IN ('CHAT', 'EVENT', 'EXPENSE', 'SETTLEMENT', 'PLAN')),
    target_id       UUID,
    attempts        INT          NOT NULL DEFAULT 0,
    next_attempt_at TIMESTAMPTZ  NOT NULL,
    created_at      TIMESTAMPTZ  NOT NULL
);
CREATE INDEX push_outbox_due_idx ON push_outbox (next_attempt_at);
CREATE INDEX push_outbox_plan_idx ON push_outbox (plan_id);    -- PlanPurgeJob's cascade
CREATE INDEX push_outbox_token_idx ON push_outbox (token);     -- forgetting a device
