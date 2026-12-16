package com.planplaytogether.user;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.UUID;

/**
 * The signed-in user's own profile — the contract's {@code UserProfile} shape (docs/api-contract.md §2).
 * Exported so the auth module can embed it in {@code AuthResponse}. Absent optional fields are omitted.
 * {@code profileComplete} is false until both handle and display name are set (the app then shows profile setup).
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record UserProfile(
        UUID id,
        String handle,
        String displayName,
        String avatarUrl,
        String bio,
        String paymentNote,
        String email,
        String phone,
        boolean profileComplete) {
}
