-- V6 added everyone_attends with DEFAULT true, which also marked events that already had attendee rows as "everyone"
-- (their rows then ignored). Restore the meaning those rows had: listed attendees. Only flips flagged events that have
-- rows — events marked "nobody" (false, no rows) and current "everyone" events (true, no rows) are untouched.
UPDATE itinerary_events e
SET everyone_attends = false
WHERE e.everyone_attends AND EXISTS (SELECT 1 FROM event_attendees a WHERE a.event_id = e.id);
