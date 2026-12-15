package com.planplaytogether.auth.api.dto;

import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;

/** {@code POST /auth/otp/verify} body. */
public record VerifyOtpRequest(
        @NotNull UUID challengeId,
        @NotNull @Pattern(regexp = "\\d{6}", message = "must be 6 digits") String code) {
}
