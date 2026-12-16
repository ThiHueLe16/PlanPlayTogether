package com.planplaytogether.auth.service;

import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.core.env.Environment;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Component;

/**
 * Dev/test SMS "delivery": sends the SMS text as an email so it shows up in mailpit (http://localhost:8025)
 * instead of being logged — codes must never appear in logs. With {@code ppt.sms.provider=mail-capture}, and only in
 * the dev/test profiles: anywhere else the application does not start.
 */
@Component
@ConditionalOnProperty(name = "ppt.sms.provider", havingValue = "mail-capture")
public class MailCaptureSmsSender implements SmsSender {

    private final JavaMailSender mailSender;
    private final OtpProperties properties;

    public MailCaptureSmsSender(JavaMailSender mailSender, OtpProperties properties, Environment environment) {
        if (!environment.matchesProfiles("dev | test")) {
            throw new IllegalStateException(
                    "ppt.sms.provider=mail-capture is for the dev and test profiles only; use twilio or none");
        }
        this.mailSender = mailSender;
        this.properties = properties;
    }

    @Override
    public void send(String phoneE164, String text) {
        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(properties.mailFrom());
        message.setTo("sms-" + phoneE164.substring(1) + "@sms.invalid");
        message.setSubject("SMS to " + phoneE164);
        message.setText(text);
        mailSender.send(message);
    }
}
