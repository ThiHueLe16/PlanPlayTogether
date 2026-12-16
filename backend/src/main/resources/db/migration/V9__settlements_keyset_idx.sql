-- Keyset pages of GET /plans/{planId}/settlements (newest first).
CREATE INDEX settlements_plan_keyset_idx ON settlements (plan_id, created_at DESC, id DESC);
