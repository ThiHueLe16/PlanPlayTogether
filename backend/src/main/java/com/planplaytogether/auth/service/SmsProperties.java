package com.planplaytogether.auth.service;

import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.sms.*}: the provider, bound so that a typo or an empty value stops the start with an error naming the
 * setting (the senders themselves are chosen by {@code @ConditionalOnProperty} on the same setting), and the global
 * budget of sign-in SMS per hour (the last line against SMS pumping: whatever gets past the per-number and per-address
 * limits, the bill stays bounded).
 */
@Validated
@ConfigurationProperties("ppt.sms")
public record SmsProperties(@NotNull SmsProvider provider, @Min(1) int maxSendsPerHour) {
}
