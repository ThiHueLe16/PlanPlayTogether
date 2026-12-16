-- "Who's going" needs three states, but event_attendees alone has two: no rows was read as "everyone", so the last
-- listed person tapping "not going" made everyone going. everyone_attends = true → everyone (attendee rows ignored);
-- false → exactly the listed people, possibly nobody (contract §7 "everyoneGoing").
ALTER TABLE itinerary_events ADD COLUMN everyone_attends BOOLEAN NOT NULL DEFAULT true;
