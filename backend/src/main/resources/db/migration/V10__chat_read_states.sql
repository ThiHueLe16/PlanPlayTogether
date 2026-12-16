-- Chat read markers move to a table the chat module owns (plan_members.last_read_message_id was never written).
CREATE TABLE chat_read_states (
    plan_id              UUID        NOT NULL REFERENCES plans (id) ON DELETE CASCADE,
    user_id              UUID        NOT NULL REFERENCES users (id),
    last_read_message_id UUID        NOT NULL REFERENCES chat_messages (id) ON DELETE CASCADE,
    last_read_at         TIMESTAMPTZ NOT NULL,   -- created_at of that message: unread = newer (created_at, id)
    PRIMARY KEY (plan_id, user_id)
);

-- Deleting messages (plan purge cascade) must find the markers that point at them without a scan.
CREATE INDEX chat_read_states_message_idx ON chat_read_states (last_read_message_id);

ALTER TABLE plan_members DROP COLUMN last_read_message_id;
