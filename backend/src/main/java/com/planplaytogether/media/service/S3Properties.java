package com.planplaytogether.media.service;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import java.net.URI;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.s3.*}: the S3-compatible bucket (Garage locally), how long pre-signed URLs live, and the upload size cap.
 * {@code endpoint} must be reachable by clients too: upload and download URLs point at it.
 */
@Validated
@ConfigurationProperties("ppt.s3")
public record S3Properties(@NotNull URI endpoint, @NotBlank String region, @NotBlank String bucket,
        @NotBlank String accessKey, @NotBlank String secretKey, boolean pathStyleAccess,
        @NotNull Duration uploadUrlTtl, @NotNull Duration downloadUrlTtl, @Positive long maxImageBytes) {
}
