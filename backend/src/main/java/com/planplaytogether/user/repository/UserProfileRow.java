package com.planplaytogether.user.repository;

import java.util.UUID;

/** Read projection of the columns behind {@code UserProfile}; avoids loading the entity for reads. */
public record UserProfileRow(
        UUID id,
        String handle,
        String displayName,
        UUID avatarMediaId,
        String bio,
        String paymentNote,
        String email,
        String phoneE164) {
}
