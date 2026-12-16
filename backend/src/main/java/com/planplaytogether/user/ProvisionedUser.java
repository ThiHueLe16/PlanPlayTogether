package com.planplaytogether.user;

/** Result of signing in with an identifier: the user's profile and whether the account was just created. */
public record ProvisionedUser(UserProfile profile, boolean created) {
}
