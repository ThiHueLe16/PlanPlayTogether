package com.planplaytogether.auth.service;

import java.net.URI;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;

/**
 * {@code ppt.sms.twilio.*}, read only when {@code ppt.sms.provider=twilio} ({@link TwilioSmsSender} checks them at
 * startup, so the other providers need none of them). The sender is either a Twilio phone number ({@code from},
 * E.164) or a Messaging Service ({@code messagingServiceSid}, {@code MG…}) — exactly one of the two.
 */
@ConfigurationProperties("ppt.sms.twilio")
public record TwilioProperties(URI baseUrl, String accountSid, String authToken, String from,
        String messagingServiceSid, Duration timeout) {

    /** Never prints the auth token. */
    @Override
    public String toString() {
        return "TwilioProperties[baseUrl=" + baseUrl + ", accountSid=" + accountSid + ", authToken=***, from=" + from
                + ", messagingServiceSid=" + messagingServiceSid + ", timeout=" + timeout + "]";
    }
}
