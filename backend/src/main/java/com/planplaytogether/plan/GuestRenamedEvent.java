package com.planplaytogether.plan;

import java.util.UUID;

/** Published when a guest's name changes, in that transaction (members' screens refresh the name). */
public record GuestRenamedEvent(UUID planId, UUID guestId, UUID actorId) {
}
