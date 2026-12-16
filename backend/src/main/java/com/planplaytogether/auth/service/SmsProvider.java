package com.planplaytogether.auth.service;

/** {@code ppt.sms.provider}: which {@link SmsSender} runs. Written {@code none}, {@code twilio}, {@code mail-capture}. */
public enum SmsProvider {
    /** No SMS: {@link UnavailableSmsSender}, the SMS channel is refused. */
    NONE,
    /** {@link TwilioSmsSender}. */
    TWILIO,
    /** {@link MailCaptureSmsSender}: SMS go to mailpit; dev/test profiles only. */
    MAIL_CAPTURE
}
