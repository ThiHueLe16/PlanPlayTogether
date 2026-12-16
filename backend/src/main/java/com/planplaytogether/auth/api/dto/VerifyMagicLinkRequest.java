package com.planplaytogether.auth.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** {@code POST /auth/magic-link/verify} body: the {@code token} query parameter of the magic link. */
public record VerifyMagicLinkRequest(@NotBlank @Size(max = 200) String token) {
}
