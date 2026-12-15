-- Media lifecycle (media module).
-- attached_at: set when a READY upload is attached to its single use (avatar, event photo, receipt, proof, chat image).
-- An upload is attached at most once; READY uploads never attached are orphans the cleanup job removes after a while.
ALTER TABLE media_objects ADD COLUMN attached_at TIMESTAMPTZ;
ALTER TABLE media_objects ADD CONSTRAINT media_objects_attached_ready
    CHECK (attached_at IS NULL OR status = 'READY');

-- Cleanup job: abandoned PENDING uploads and unattached READY ones, oldest first.
CREATE INDEX media_objects_unattached_idx ON media_objects (created_at) WHERE attached_at IS NULL;
-- media_objects_owner_idx (V2) served no query: owner_id is only ever read together with the row's id.
DROP INDEX media_objects_owner_idx;

-- Upload rate limit. Append-only (pruned by MediaCleanupJob after the window): media_objects rows are deleted when an
-- upload is released, so counting them could be bypassed by upload → attach → replace loops.
CREATE TABLE media_upload_requests (
    owner_id     UUID        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    requested_at TIMESTAMPTZ NOT NULL
);
CREATE INDEX media_upload_requests_owner_idx ON media_upload_requests (owner_id, requested_at);
CREATE INDEX media_upload_requests_time_idx ON media_upload_requests (requested_at);

-- Outbox of S3 objects to delete (also the client-writable upload key once an upload is completed and copied to its
-- final key). Rows are added in the same transaction that removes (or will cascade away) the
-- media_objects rows, so a key is never lost; MediaCleanupJob deletes the objects from S3 and then these rows.
-- No FK: the media_objects rows are gone by the time the job runs.
CREATE TABLE media_deletions (
    object_key VARCHAR(512) PRIMARY KEY,
    queued_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    attempts   INT          NOT NULL DEFAULT 0
);
-- Batches take the fewest attempts first, so keys S3 keeps refusing cannot block the others.
CREATE INDEX media_deletions_queue_idx ON media_deletions (attempts, queued_at);
