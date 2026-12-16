package com.planplaytogether.auth.service;

import java.net.http.HttpClient;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.condition.ConditionalOnProperty;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;
import org.springframework.web.client.RestClientResponseException;

/**
 * Sends SMS through Twilio's Messages API ({@code POST /2010-04-01/Accounts/{sid}/Messages.json}, form-encoded, HTTP
 * Basic auth with the account SID and auth token). Active with {@code ppt.sms.provider=twilio}. A successful
 * {@link #send} means Twilio <em>accepted</em> the message; whether it was delivered is only known later (status
 * callbacks, not used). No retries: a retried POST could send the code twice.
 * <p>Twilio errors that concern the recipient ({@link #RECIPIENT_ERRORS}) → {@link SmsRecipientRejectedException};
 * everything else (network, timeout, 5xx, 429, bad credentials) → {@link SmsDeliveryException}. Logs carry only the
 * HTTP status and Twilio's error code: never the number, the text (it holds the code) or Twilio's error message
 * (which may quote the number).
 */
@Component
@ConditionalOnProperty(name = "ppt.sms.provider", havingValue = "twilio")
public class TwilioSmsSender implements SmsSender {

    /**
     * Twilio error codes that mean "this number cannot get our SMS": 21211 invalid 'To', 21214 'To' cannot be
     * reached, 21217 not a valid number, 21219 unverified number (trial account), 21408 region not enabled, 21610
     * unsubscribed (replied STOP), 21612 cannot route to this number, 21614 not a mobile number.
     */
    static final Set<Integer> RECIPIENT_ERRORS = Set.of(21211, 21214, 21217, 21219, 21408, 21610, 21612, 21614);

    /** Recipient errors we can fix on our side (21219 trial account, 21408 country not enabled): logged as warnings. */
    static final Set<Integer> OPERATOR_FIXABLE = Set.of(21219, 21408);

    private static final Duration DEFAULT_TIMEOUT = Duration.ofSeconds(5);   // only until requireValid refuses
    private static final Logger log = LoggerFactory.getLogger(TwilioSmsSender.class);

    private final RestClient http;
    private final TwilioProperties properties;

    @Autowired
    public TwilioSmsSender(TwilioProperties properties) {
        this(RestClient.builder().requestFactory(requestFactory(properties)), properties);
    }

    /** For tests: {@code builder} may be bound to a mock server. */
    TwilioSmsSender(RestClient.Builder builder, TwilioProperties properties) {
        requireValid(properties);
        this.properties = properties;
        this.http = builder.baseUrl(properties.baseUrl().toString())
                .defaultHeaders(headers -> headers.setBasicAuth(properties.accountSid(), properties.authToken()))
                .build();
    }

    @Override
    public void send(String phoneE164, String text) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("To", phoneE164);
        if (!blank(properties.messagingServiceSid())) {
            form.add("MessagingServiceSid", properties.messagingServiceSid());
        } else {
            form.add("From", properties.from());
        }
        form.add("Body", text);
        try {
            http.post()
                    .uri("/2010-04-01/Accounts/{sid}/Messages.json", properties.accountSid())
                    .contentType(MediaType.APPLICATION_FORM_URLENCODED)
                    .body(form)
                    .retrieve()
                    .onStatus(HttpStatusCode::is3xxRedirection, (request, response) -> {
                        // Redirects are not followed (the Basic auth header must not go elsewhere): not sent.
                        throw new SmsDeliveryException("Twilio answered " + response.getStatusCode().value());
                    })
                    .toBodilessEntity();
        } catch (HttpClientErrorException ex) {
            Integer code = errorCode(ex);
            if (code != null && RECIPIENT_ERRORS.contains(code)) {
                if (OPERATOR_FIXABLE.contains(code)) {
                    log.warn("Twilio refused the recipient because of our account setup (trial account or geo "
                            + "permissions): status={}, code={}", ex.getStatusCode().value(), code);
                } else {
                    log.info("Twilio refused the recipient: status={}, code={}", ex.getStatusCode().value(), code);
                }
                throw new SmsRecipientRejectedException("Twilio refused the recipient (code " + code + ")");
            }
            log.error("Twilio refused the request: status={}, code={}", ex.getStatusCode().value(), code);
            throw new SmsDeliveryException("Twilio answered " + ex.getStatusCode().value() + " (code " + code + ")");
        } catch (RestClientResponseException ex) {
            log.warn("Twilio failed: status={}, code={}", ex.getStatusCode().value(), errorCode(ex));
            throw new SmsDeliveryException("Twilio answered " + ex.getStatusCode().value());
        } catch (SmsDeliveryException ex) {
            log.warn("Twilio failed: {}", ex.getMessage());
            throw ex;
        } catch (RestClientException ex) {
            // The exception text names the request URL; only the root cause's type is logged.
            log.warn("Twilio request failed: {}", rootCause(ex).getClass().getSimpleName());
            throw new SmsDeliveryException("Twilio request failed: " + rootCause(ex).getClass().getSimpleName());
        }
    }

    private static Integer errorCode(RestClientResponseException ex) {
        try {
            TwilioError error = ex.getResponseBodyAs(TwilioError.class);
            return error == null ? null : error.code();
        } catch (RuntimeException unreadable) {
            return null;
        }
    }

    private static Throwable rootCause(Throwable ex) {
        Throwable cause = ex;
        while (cause.getCause() != null && cause.getCause() != cause) {
            cause = cause.getCause();
        }
        return cause;
    }

    /** Fails startup with every missing or conflicting setting named (values are never echoed). */
    private static void requireValid(TwilioProperties properties) {
        List<String> problems = new ArrayList<>();
        if (properties.baseUrl() == null) {
            problems.add("ppt.sms.twilio.base-url is missing");
        }
        if (blank(properties.accountSid())) {
            problems.add("ppt.sms.twilio.account-sid (TWILIO_ACCOUNT_SID) is missing");
        }
        if (blank(properties.authToken())) {
            problems.add("ppt.sms.twilio.auth-token (TWILIO_AUTH_TOKEN) is missing");
        }
        if (blank(properties.from()) == blank(properties.messagingServiceSid())) {
            problems.add("set exactly one of ppt.sms.twilio.from (TWILIO_FROM) and "
                    + "ppt.sms.twilio.messaging-service-sid (TWILIO_MESSAGING_SERVICE_SID)");
        } else if (!blank(properties.from()) && !properties.from().matches("\\+[1-9]\\d{1,14}")) {
            problems.add("ppt.sms.twilio.from must be an E.164 number such as +4915112345678");
        } else if (!blank(properties.messagingServiceSid()) && !properties.messagingServiceSid().startsWith("MG")) {
            problems.add("ppt.sms.twilio.messaging-service-sid must start with MG");
        }
        if (properties.timeout() == null || properties.timeout().isNegative() || properties.timeout().isZero()) {
            problems.add("ppt.sms.twilio.timeout must be positive");
        }
        if (!problems.isEmpty()) {
            throw new IllegalStateException("Twilio SMS is misconfigured: " + String.join("; ", problems));
        }
    }

    private static boolean blank(String value) {
        return value == null || value.isBlank();
    }

    private static JdkClientHttpRequestFactory requestFactory(TwilioProperties properties) {
        HttpClient client = HttpClient.newBuilder()
                .connectTimeout(properties.timeout() == null ? DEFAULT_TIMEOUT : properties.timeout())
                .followRedirects(HttpClient.Redirect.NEVER)
                .build();
        JdkClientHttpRequestFactory factory = new JdkClientHttpRequestFactory(client);
        if (properties.timeout() != null) {
            factory.setReadTimeout(properties.timeout());
        }
        return factory;
    }
}
