package com.planplaytogether.auth.service;

/**
 * Delivers an SMS; {@code ppt.sms.provider} picks the implementation: {@code twilio} ({@link TwilioSmsSender}),
 * {@code mail-capture} (dev/test, {@link MailCaptureSmsSender}) or {@code none} ({@link UnavailableSmsSender}, the
 * default: SMS sign-in is refused cleanly while email keeps working). Implementations must never log the message text
 * (it holds the code) or the number.
 * <p>{@link #send} throws {@link SmsRecipientRejectedException} when the number cannot get an SMS and
 * {@link SmsDeliveryException} when the provider could not be reached or failed.
 */
public interface SmsSender {

    /** False when no SMS provider is configured; {@code otp/request} then rejects the SMS channel up front. */
    default boolean available() {
        return true;
    }

    void send(String phoneE164, String text);
}
