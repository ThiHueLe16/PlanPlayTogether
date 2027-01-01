package com.planplaytogether.user.repository;

import java.util.UUID;

/** What a {@code UserSummary} is built from; the avatar URL is signed from {@code avatarMediaId}. */
public record UserSummaryRow(UUID id, String handle, String displayName, UUID avatarMediaId, String kind) {

    public static final String GUEST = "GUEST";

    public boolean isGuest() {
        return GUEST.equals(kind);
    }
}
