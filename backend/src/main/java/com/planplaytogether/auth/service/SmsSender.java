package com.planplaytogether.auth.service;

/**
 * Delivers an SMS. Dev/test use {@link MailCaptureSmsSender}; other profiles get {@link UnavailableSmsSender} until a
 * real provider (e.g. Twilio) is added, so SMS sign-in is refused cleanly while email sign-in keeps working.
 * Implementations must never log the message text (it holds the code).
 */
public interface SmsSender {

    /** False when no SMS provider is configured; {@code otp/request} then rejects the SMS channel up front. */
    default boolean available() {
        return true;
    }

    void send(String phoneE164, String text);
}
