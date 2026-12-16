package com.planplaytogether.auth.service;

import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.stereotype.Component;
import org.springframework.web.util.UriComponentsBuilder;

/** Sends the sign-in email: the 6-digit code and the magic link. Never logs either. */
@Component
public class EmailOtpSender {

    private final JavaMailSender mailSender;
    private final OtpProperties properties;

    public EmailOtpSender(JavaMailSender mailSender, OtpProperties properties) {
        this.mailSender = mailSender;
        this.properties = properties;
    }

    public void send(String email, String code, String magicToken) {
        SimpleMailMessage message = new SimpleMailMessage();
        message.setFrom(properties.mailFrom());
        message.setTo(email);
        message.setSubject("Your PlanPlayTogether sign-in code");
        message.setText("""
                Your sign-in code is %s. It expires in %d minutes.

                Or open this link on your phone to sign in:
                %s

                If you didn't try to sign in, you can ignore this email.
                """.formatted(code, properties.ttl().toMinutes(), magicLink(magicToken)));
        mailSender.send(message);
    }

    private String magicLink(String magicToken) {
        return UriComponentsBuilder.fromUriString(properties.magicLinkBaseUrl())
                .queryParam("token", magicToken)
                .build()
                .toUriString();
    }
}
