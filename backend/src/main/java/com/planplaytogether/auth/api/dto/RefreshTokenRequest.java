package com.planplaytogether.auth.api.dto;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

/** {@code POST /auth/refresh} and {@code POST /auth/logout} body. */
public record RefreshTokenRequest(@NotBlank @Size(max = 200) String refreshToken) {
}
