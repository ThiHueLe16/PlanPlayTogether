package com.planplaytogether.user.repository;

import java.util.UUID;

/** Only the columns others may see ({@code PublicProfile}): contact details are never even loaded. */
public record PublicProfileRow(
        UUID id, String handle, String displayName, UUID avatarMediaId, String paymentNote, String kind) {
}
