-- AuthCleanupJob: candidates by expiry, and the per-family "newest token still valid?" probe index-only.
CREATE INDEX refresh_tokens_expires_idx        ON refresh_tokens (expires_at);
CREATE INDEX refresh_tokens_family_expires_idx ON refresh_tokens (family_id, expires_at);
