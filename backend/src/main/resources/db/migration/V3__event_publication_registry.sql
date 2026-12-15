-- Spring Modulith event publication registry (spring-modulith-events-jpa 2.2).
-- Domain events between modules (e.g. ExpenseLoggedEvent -> chat SYSTEM message) are stored here inside the
-- publishing transaction and marked complete once each listener succeeds, so no event is lost on a crash.
-- Columns match org.springframework.modulith.events.jpa.JpaEventPublication; Hibernate validates them at startup.

CREATE TABLE event_publication (
    id                     UUID        PRIMARY KEY,
    listener_id            TEXT        NOT NULL,
    event_type             TEXT        NOT NULL,
    serialized_event       TEXT        NOT NULL,
    publication_date       TIMESTAMPTZ NOT NULL,
    completion_date        TIMESTAMPTZ,
    status                 TEXT,
    completion_attempts    INT         NOT NULL DEFAULT 0,
    last_resubmission_date TIMESTAMPTZ
);

-- Incomplete publications are resubmitted on restart; keep that lookup cheap.
CREATE INDEX event_publication_incomplete_idx ON event_publication (publication_date) WHERE completion_date IS NULL;
CREATE INDEX event_publication_listener_idx   ON event_publication (listener_id);

CREATE TABLE event_publication_archive (
    id                     UUID        PRIMARY KEY,
    listener_id            TEXT        NOT NULL,
    event_type             TEXT        NOT NULL,
    serialized_event       TEXT        NOT NULL,
    publication_date       TIMESTAMPTZ NOT NULL,
    completion_date        TIMESTAMPTZ,
    status                 TEXT,
    completion_attempts    INT         NOT NULL DEFAULT 0,
    last_resubmission_date TIMESTAMPTZ
);
