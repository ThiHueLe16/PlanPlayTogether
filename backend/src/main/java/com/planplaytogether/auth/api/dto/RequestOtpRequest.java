package com.planplaytogether.auth.api.dto;

import com.planplaytogether.auth.domain.OtpChannel;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;

/** {@code POST /auth/otp/request} body. Format checks on {@code identifier} happen in the service per channel. */
public record RequestOtpRequest(
        @NotNull OtpChannel channel,
        @NotBlank @Size(max = 320) String identifier) {
}
