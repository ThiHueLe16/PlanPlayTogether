package com.planplaytogether.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.content;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.header;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.method;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withException;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;

import java.net.SocketTimeoutException;
import java.net.URI;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.http.HttpMethod;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.util.LinkedMultiValueMap;
import org.springframework.util.MultiValueMap;
import org.springframework.web.client.RestClient;

class TwilioSmsSenderTest {

    private static final String SID = "AC0123456789abcdef0123456789abcdef";
    private static final String URL = "https://twilio.test/2010-04-01/Accounts/" + SID + "/Messages.json";
    private static final String CREATED = """
            {"sid":"SM1","status":"queued","to":"+4915112345678"}""";

    private MockRestServiceServer server;

    private TwilioSmsSender sender(String from, String messagingServiceSid) {
        RestClient.Builder builder = RestClient.builder();
        server = MockRestServiceServer.bindTo(builder).build();
        return new TwilioSmsSender(builder, properties(from, messagingServiceSid));
    }

    private static TwilioProperties properties(String from, String messagingServiceSid) {
        return new TwilioProperties(URI.create("https://twilio.test"), SID, "secret-token", from, messagingServiceSid,
                Duration.ofSeconds(5));
    }

    @Test
    void postsTheFormWithBasicAuthFromANumber() {
        TwilioSmsSender sender = sender("+15005550006", "");
        server.expect(requestTo(URL))
                .andExpect(method(HttpMethod.POST))
                .andExpect(header("Authorization", "Basic " + Base64.getEncoder()
                        .encodeToString((SID + ":secret-token").getBytes(StandardCharsets.UTF_8))))
                .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_FORM_URLENCODED))
                .andExpect(content().formData(form("From", "+15005550006")))
                .andRespond(withStatus(HttpStatus.CREATED).contentType(MediaType.APPLICATION_JSON).body(CREATED));

        sender.send("+4915112345678", "Your code is 123456");
        server.verify();
    }

    @Test
    void usesTheMessagingServiceInsteadOfANumber() {
        TwilioSmsSender sender = sender(null, "MG0123456789abcdef0123456789abcdef");
        server.expect(requestTo(URL))
                .andExpect(content().formData(form("MessagingServiceSid", "MG0123456789abcdef0123456789abcdef")))
                .andRespond(withStatus(HttpStatus.CREATED).contentType(MediaType.APPLICATION_JSON).body(CREATED));

        sender.send("+4915112345678", "Your code is 123456");
        server.verify();
    }

    @ParameterizedTest
    @ValueSource(ints = {21211, 21214, 21217, 21219, 21408, 21610, 21612, 21614})
    void recipientErrorsMeanTheNumberCannotGetAnSms(int code) {
        TwilioSmsSender sender = sender("+15005550006", null);
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.BAD_REQUEST)
                .contentType(MediaType.APPLICATION_JSON)
                .body("{\"code\":" + code + ",\"message\":\"The 'To' number +4915112345678 is not valid.\",\"status\":400}"));

        assertThatThrownBy(() -> sender.send("+4915112345678", "Your code is 123456"))
                .isInstanceOf(SmsRecipientRejectedException.class)
                .hasMessageNotContaining("+4915112345678");
    }

    @Test
    void badCredentialsAreADeliveryFailure() {
        TwilioSmsSender sender = sender("+15005550006", null);
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.UNAUTHORIZED)
                .contentType(MediaType.APPLICATION_JSON)
                .body("{\"code\":20003,\"message\":\"Authenticate\",\"status\":401}"));

        assertThatThrownBy(() -> sender.send("+4915112345678", "Your code is 123456"))
                .isInstanceOf(SmsDeliveryException.class)
                .hasMessageContaining("20003");
    }

    @Test
    void serverErrorsThrottlingUnreadableBodiesAndTimeoutsAreDeliveryFailures() {
        TwilioSmsSender sender = sender("+15005550006", null);
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.INTERNAL_SERVER_ERROR));
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS)
                .contentType(MediaType.APPLICATION_JSON).body("{\"code\":20429,\"status\":429}"));
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.BAD_REQUEST)
                .contentType(MediaType.TEXT_HTML).body("<html>oops</html>"));
        server.expect(requestTo(URL)).andRespond(withException(new SocketTimeoutException("timed out")));

        for (int i = 0; i < 4; i++) {
            assertThatThrownBy(() -> sender.send("+4915112345678", "Your code is 123456"))
                    .isInstanceOf(SmsDeliveryException.class)
                    .hasMessageNotContaining("+4915112345678")
                    .hasMessageNotContaining("123456");
        }
        server.verify();
    }

    @Test
    void aRedirectIsNotFollowedAndCountsAsNotSent() {
        TwilioSmsSender sender = sender("+15005550006", null);
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.TEMPORARY_REDIRECT)
                .header("Location", "https://elsewhere.test/"));

        assertThatThrownBy(() -> sender.send("+4915112345678", "Your code is 123456"))
                .isInstanceOf(SmsDeliveryException.class);
        server.verify();
    }

    @Test
    void propertiesNeverPrintTheAuthToken() {
        assertThat(properties("+15005550006", null).toString()).doesNotContain("secret-token").contains("authToken=***");
    }

    @Test
    void misconfigurationFailsAtStartupNamingEverySettingButNoValue() {
        assertThatThrownBy(() -> new TwilioSmsSender(RestClient.builder(),
                new TwilioProperties(URI.create("https://twilio.test"), "", "", "", "", Duration.ofSeconds(5))))
                .isInstanceOf(IllegalStateException.class)
                .hasMessageContaining("account-sid")
                .hasMessageContaining("auth-token")
                .hasMessageContaining("exactly one");
        assertThatThrownBy(() -> new TwilioSmsSender(RestClient.builder(),
                properties("+15005550006", "MG0123456789abcdef0123456789abcdef")))
                .hasMessageContaining("exactly one");
        assertThatThrownBy(() -> new TwilioSmsSender(RestClient.builder(), properties("015112345678", null)))
                .hasMessageContaining("E.164")
                .hasMessageNotContaining("015112345678");
        assertThatThrownBy(() -> new TwilioSmsSender(RestClient.builder(), properties(null, "XX123")))
                .hasMessageContaining("MG");
        assertThatThrownBy(() -> new TwilioSmsSender(RestClient.builder(), new TwilioProperties(
                URI.create("https://twilio.test"), SID, "secret-token", "+15005550006", null, Duration.ZERO)))
                .hasMessageContaining("timeout")
                .hasMessageNotContaining("secret-token");
        assertThat(new TwilioSmsSender(RestClient.builder(), properties("+15005550006", null)).available()).isTrue();
    }

    private static MultiValueMap<String, String> form(String senderField, String senderValue) {
        MultiValueMap<String, String> form = new LinkedMultiValueMap<>();
        form.add("To", "+4915112345678");
        form.add(senderField, senderValue);
        form.add("Body", "Your code is 123456");
        return form;
    }
}
