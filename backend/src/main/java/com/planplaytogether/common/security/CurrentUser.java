package com.planplaytogether.common.security;

import java.util.UUID;

/**
 * The authenticated caller, taken from the access token. Controllers receive it with
 * {@code @AuthenticationPrincipal CurrentUser user}.
 */
public record CurrentUser(UUID id) {
}
