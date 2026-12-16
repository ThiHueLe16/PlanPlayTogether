package com.planplaytogether.fx.service;

import java.math.BigDecimal;
import java.net.http.HttpClient;
import java.time.ZoneId;
import java.util.Optional;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.HttpStatus;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.HttpClientErrorException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientException;

/**
 * Rates from <a href="https://frankfurter.dev">Frankfurter</a>: the European Central Bank's reference rates (about
 * 30 currencies, published on TARGET working days around 16:00 Frankfurt time (CET/CEST); cross rates are computed
 * through EUR). Free and keyless; only the currency pair is sent. A currency Frankfurter does not quote (e.g. VND,
 * KWD) answers {@code 404 {"message":"not found"}} → empty; any other error or odd body → unavailable.
 */
@Component
public class FrankfurterFxRateProvider implements FxRateProvider {

    static final String SOURCE = "ECB";
    /** ECB reference rates are published around 16:00 Frankfurt local time. */
    private static final ZoneId ECB_ZONE = ZoneId.of("Europe/Berlin");

    private final RestClient http;

    @Autowired
    public FrankfurterFxRateProvider(FxProperties properties) {
        this(RestClient.builder().requestFactory(requestFactory(properties)), properties);
    }

    /** For tests: {@code builder} may be bound to a mock server. */
    FrankfurterFxRateProvider(RestClient.Builder builder, FxProperties properties) {
        this.http = builder.baseUrl(properties.providerBaseUrl().toString()).build();
    }

    @Override
    public Optional<ProviderRate> latest(String from, String to) {
        FrankfurterResponse body;
        try {
            body = http.get()
                    .uri(uri -> uri.path("/latest").queryParam("base", from).queryParam("symbols", to).build())
                    .retrieve()
                    .body(FrankfurterResponse.class);
        } catch (HttpClientErrorException ex) {
            if (ex.getStatusCode().isSameCodeAs(HttpStatus.NOT_FOUND)
                    && ex.getResponseBodyAsString().contains("\"not found\"")) {
                return Optional.empty();   // currency not quoted
            }
            // A bare 404 (wrong base URL, retired API version) must not look like "no rate" for an hour.
            throw new FxProviderUnavailableException("Frankfurter answered " + ex.getStatusCode().value(), ex);
        } catch (RestClientException ex) {
            throw new FxProviderUnavailableException("Frankfurter request failed", ex);
        }
        if (body == null || body.date() == null || body.rates() == null || !from.equals(body.base())
                || body.amount() == null || body.amount().compareTo(BigDecimal.ONE) != 0
                || body.rates().get(to) == null) {
            throw new FxProviderUnavailableException("Frankfurter answered an unexpected body", null);
        }
        return Optional.of(new ProviderRate(body.rates().get(to), SOURCE,
                body.date().atTime(16, 0).atZone(ECB_ZONE).toInstant()));
    }

    private static JdkClientHttpRequestFactory requestFactory(FxProperties properties) {
        HttpClient client = HttpClient.newBuilder()
                .connectTimeout(properties.providerTimeout())
                .followRedirects(HttpClient.Redirect.NEVER)
                .build();
        JdkClientHttpRequestFactory factory = new JdkClientHttpRequestFactory(client);
        factory.setReadTimeout(properties.providerTimeout());
        return factory;
    }
}
