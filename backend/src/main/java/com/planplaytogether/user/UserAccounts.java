package com.planplaytogether.user;

import java.util.Collection;
import java.util.Map;
import java.util.Optional;
import java.util.UUID;

/**
 * User-account operations other modules may call (exported; implemented in {@code user/service}).
 * Identifiers must already be normalized: lower-case email, or E.164 phone.
 */
public interface UserAccounts {

    /** Finds the user with this email or creates one; safe under concurrent sign-ins with the same email. */
    ProvisionedUser provisionByEmail(String normalizedEmail);

    /** Finds the user with this E.164 phone number or creates one; safe under concurrent sign-ins. */
    ProvisionedUser provisionByPhone(String phoneE164);

    /** @throws com.planplaytogether.common.error.DomainException {@code USER_NOT_FOUND} */
    UserProfile profileOf(UUID userId);

    /**
     * The public profile of a user, or empty if there is none. The caller decides who may see it (plan module:
     * only people who share a plan). Must also be empty for deactivated/deleted accounts once those exist, so
     * {@code GET /users/{userId}} keeps answering them like unknown ids.
     */
    Optional<PublicProfile> publicProfileOf(UUID userId);

    /** Public summaries of many users in one query; unknown ids are simply absent from the map. */
    Map<UUID, UserSummary> summariesOf(Collection<UUID> userIds);
}
