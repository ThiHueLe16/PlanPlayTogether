package com.planplaytogether.auth.service;

import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

/**
 * Placeholder outside dev/test until an SMS provider is integrated: reports itself unavailable, so
 * {@code POST /auth/otp/request} with {@code channel: SMS} answers {@code 400 VALIDATION_FAILED} (field
 * {@code channel}) instead of the application failing to start. Replace it with the real provider bean.
 */
@Component
@Profile("!dev & !test")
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
