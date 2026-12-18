-- What changed in a plan's itinerary and expenses (also edits and photos, which write no chat line), for the
-- per-section unread badges. Written by the chat module from domain events; unread = rows after my seen marker,
-- after my join, not by me, counted per distinct entity.
CREATE TABLE plan_activity (
    id         BIGSERIAL   PRIMARY KEY,
    plan_id    UUID        NOT NULL REFERENCES plans (id) ON DELETE CASCADE,
    section    VARCHAR(16) NOT NULL CHECK (section IN ('ITINERARY', 'EXPENSES')),
    entity_id  UUID        NOT NULL,   -- event, expense or settlement
    actor_id   UUID        NOT NULL REFERENCES users (id),
    created_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX plan_activity_section_idx ON plan_activity (plan_id, section, id);
CREATE INDEX plan_activity_created_idx ON plan_activity (created_at);   -- PlanActivityCleanupJob

-- How far each member has looked into a section: the newest plan_activity id at the time (moves forward only).
CREATE TABLE plan_section_reads (
    plan_id      UUID        NOT NULL REFERENCES plans (id) ON DELETE CASCADE,
    user_id      UUID        NOT NULL REFERENCES users (id),
    section      VARCHAR(16) NOT NULL CHECK (section IN ('ITINERARY', 'EXPENSES')),
    last_seen_id BIGINT      NOT NULL,
    PRIMARY KEY (plan_id, user_id, section)
);
