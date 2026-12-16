package com.planplaytogether.auth.service;

import jakarta.validation.constraints.NotNull;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * {@code ppt.sms.provider}, bound so that a typo or an empty value stops the start with an error naming the setting
 * (the senders themselves are chosen by {@code @ConditionalOnProperty} on the same setting).
 */
@Validated
@ConfigurationProperties("ppt.sms")
public record SmsProperties(@NotNull SmsProvider provider) {
}
