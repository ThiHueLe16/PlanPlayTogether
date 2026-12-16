-- PlanPurgeJob deletes a plan in one statement and relies on ON DELETE CASCADE. media_objects cascades directly from
-- plans, but the rows that point at media (event photos via itinerary_events, chat images, receipts, proofs) are
-- removed by the same cascade in a later step, so these NO ACTION FKs failed mid-cascade
-- ("media_objects ... still referenced from event_photos"). Make them DEFERRABLE INITIALLY IMMEDIATE like the
-- membership/currency FKs: normal requests are unchanged, and the purge's SET CONSTRAINTS ALL DEFERRED checks
-- them at commit, when every referencing row is gone.
ALTER TABLE event_photos  ALTER CONSTRAINT event_photos_media_id_fkey         DEFERRABLE INITIALLY IMMEDIATE;
ALTER TABLE chat_messages ALTER CONSTRAINT chat_messages_media_id_fkey        DEFERRABLE INITIALLY IMMEDIATE;
ALTER TABLE expenses      ALTER CONSTRAINT expenses_receipt_media_id_fkey     DEFERRABLE INITIALLY IMMEDIATE;
ALTER TABLE settlements   ALTER CONSTRAINT settlements_proof_media_id_fkey    DEFERRABLE INITIALLY IMMEDIATE;
