package com.planplaytogether.auth.service;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.stereotype.Component;

/**
 * {@code ppt.sms.provider=none} (application.yml's default): reports itself unavailable, so {@code POST /auth/otp/request} with
 * {@code channel: SMS} answers {@code 400 VALIDATION_FAILED} (field {@code channel}) while email sign-in keeps working.
 */
@Component
@ConditionalOnProperty(name = "ppt.sms.provider", havingValue = "none")
public class UnavailableSmsSender implements SmsSender {

    @Override
    public boolean available() {
        return false;
    }

    @Override
    public void send(String phoneE164, String text) {
        throw new IllegalStateException("No SMS provider configured");
    }
}
