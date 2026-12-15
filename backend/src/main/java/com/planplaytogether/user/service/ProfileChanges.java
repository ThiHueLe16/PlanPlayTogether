package com.planplaytogether.user.service;

import java.util.Optional;
import java.util.UUID;

/**
 * A partial profile update with PATCH semantics, per field: {@code null} = absent (leave unchanged),
 * {@code Optional.empty()} = sent as JSON {@code null} (clear), {@code Optional.of(v)} = set to v.
 */
public record ProfileChanges(
        Optional<String> handle,
        Optional<String> displayName,
        Optional<String> bio,
        Optional<String> paymentNote,
        Optional<UUID> avatarMediaId) {
}
