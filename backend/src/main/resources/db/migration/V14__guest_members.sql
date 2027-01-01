-- Guest members: people in a plan without an account yet (contract §6 "Guests"). A guest is a users row of kind
-- GUEST (a name only: no email, phone or handle, so it can never sign in) plus an ACTIVE plan_members row whose
-- added_by is set, so expenses, splits, balances and attendees work for guests unchanged.

ALTER TABLE users ADD COLUMN kind VARCHAR(8) NOT NULL DEFAULT 'REGULAR'
    CONSTRAINT users_kind_check CHECK (kind IN ('REGULAR', 'GUEST'));

ALTER TABLE users DROP CONSTRAINT users_has_identifier;
ALTER TABLE users ADD CONSTRAINT users_has_identifier
    CHECK (kind = 'GUEST' OR email IS NOT NULL OR phone_e164 IS NOT NULL);
ALTER TABLE users ADD CONSTRAINT users_guest_shape
    CHECK (kind <> 'GUEST' OR (display_name IS NOT NULL AND email IS NULL AND phone_e164 IS NULL AND handle IS NULL));

-- Set once a guest is claimed by a real member (the account their expenses moved to).
ALTER TABLE users ADD COLUMN merged_into UUID REFERENCES users (id);

-- Who added the guest (may rename/remove it besides the owner); NULL for everyone who joined themselves.
ALTER TABLE plan_members ADD COLUMN added_by UUID REFERENCES users (id);
