package com.planplaytogether.fx.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.client.match.MockRestRequestMatchers.requestTo;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withServerError;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withStatus;
import static org.springframework.test.web.client.response.MockRestResponseCreators.withSuccess;

import java.math.BigDecimal;
import java.net.URI;
import java.time.Duration;
import java.time.Instant;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.test.web.client.MockRestServiceServer;
import org.springframework.web.client.RestClient;

class FrankfurterFxRateProviderTest {

    private static final String URL = "https://fx.test/v1/latest?base=JPY&symbols=EUR";

    private MockRestServiceServer server;
    private FrankfurterFxRateProvider provider;

    @BeforeEach
    void setUp() {
        RestClient.Builder builder = RestClient.builder();
        server = MockRestServiceServer.bindTo(builder).build();
        provider = new FrankfurterFxRateProvider(builder, new FxProperties(URI.create("https://fx.test/v1"),
                Duration.ofSeconds(3), Duration.ofHours(1), Duration.ofMinutes(1)));
    }

    @Test
    void readsTheRateExactlyWithTheEcbDate() {
        server.expect(requestTo(URL)).andRespond(withSuccess("""
                {"amount":1.0,"base":"JPY","date":"2026-12-15","rates":{"EUR":0.12345678901234567890}}""",
                MediaType.APPLICATION_JSON));

        ProviderRate rate = provider.latest("JPY", "EUR").orElseThrow();

        // A double could not hold these digits: the value is parsed from the JSON text.
        assertThat(rate.rate().toPlainString()).isEqualTo("0.12345678901234567890");
        assertThat(rate.source()).isEqualTo("ECB");
        assertThat(rate.asOf()).isEqualTo(Instant.parse("2026-12-15T15:00:00Z"));   // 16:00 CET
        server.verify();
    }

    @Test
    void readsTheExponentFormAndUsesFrankfurtSummerTime() {
        server.expect(requestTo(URL)).andRespond(withSuccess("""
                {"amount":1.0,"base":"JPY","date":"2026-07-15","rates":{"EUR":5.66e-05}}""",
                MediaType.APPLICATION_JSON));

        ProviderRate rate = provider.latest("JPY", "EUR").orElseThrow();

        assertThat(rate.rate()).isEqualByComparingTo(new BigDecimal("0.0000566"));
        assertThat(rate.asOf()).isEqualTo(Instant.parse("2026-07-15T14:00:00Z"));   // 16:00 CEST
    }

    @Test
    void aPairTheProviderDoesNotQuoteIsEmpty() {
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.NOT_FOUND)
                .body("{\"message\":\"not found\"}").contentType(MediaType.APPLICATION_JSON));
        assertThat(provider.latest("JPY", "EUR")).isEmpty();
    }

    @Test
    void errorsAndOddBodiesMeanTheProviderIsUnavailable() {
        server.expect(requestTo(URL)).andRespond(withServerError());
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);

        server.reset();
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.TOO_MANY_REQUESTS));
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);

        server.reset();
        server.expect(requestTo(URL)).andRespond(withSuccess("""
                {"amount":1.0,"base":"USD","date":"2026-12-15","rates":{"EUR":0.9}}""", MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);

        server.reset();
        server.expect(requestTo(URL)).andRespond(withSuccess("<html>", MediaType.TEXT_HTML));
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);

        // A bare 404 (wrong base URL / retired API) is an outage, not "no rate" for an hour.
        server.reset();
        server.expect(requestTo(URL)).andRespond(withStatus(HttpStatus.NOT_FOUND).body("<html>Not Found</html>"));
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);

        server.reset();
        server.expect(requestTo(URL)).andRespond(withSuccess("""
                {"amount":1.0,"base":"JPY","date":"2026-12-15","rates":{}}""", MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);

        server.reset();
        server.expect(requestTo(URL)).andRespond(withSuccess("""
                {"amount":100.0,"base":"JPY","date":"2026-12-15","rates":{"EUR":0.57}}""",
                MediaType.APPLICATION_JSON));
        assertThatThrownBy(() -> provider.latest("JPY", "EUR")).isInstanceOf(FxProviderUnavailableException.class);
    }
}
