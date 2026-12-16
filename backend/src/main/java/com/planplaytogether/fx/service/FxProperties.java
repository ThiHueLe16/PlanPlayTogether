package com.planplaytogether.fx.service;

import jakarta.validation.constraints.NotNull;
import java.net.URI;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.fx.*}: the rate provider's base URL and timeout, how long an answer (rate or "no rate for this pair")
 * is cached, and how long a provider failure is remembered before the provider is asked again.
 */
@Validated
@ConfigurationProperties("ppt.fx")
public record FxProperties(@NotNull URI providerBaseUrl, @NotNull Duration providerTimeout,
        @NotNull Duration cacheTtl, @NotNull Duration failureCacheTtl) {
}
