package com.planplaytogether.fx.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.ArgumentMatchers.isNull;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.money.FxRate;
import java.math.BigDecimal;
import java.net.URI;
import java.time.Duration;
import java.time.Instant;
import java.util.Optional;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class SuggestedRateServiceTest {

    private static final Instant AS_OF = Instant.parse("2026-12-15T15:00:00Z");
    private static final Duration TTL = Duration.ofHours(1);
    private static final Duration FAILURE_TTL = Duration.ofMinutes(1);

    private final FxRateProvider provider = mock(FxRateProvider.class);
    private final FxRateCache cache = mock(FxRateCache.class);
    private SuggestedRateService service;

    @BeforeEach
    void setUp() {
        when(cache.get(any(), any())).thenReturn(Optional.empty());
        service = new SuggestedRateService(provider, cache,
                new FxProperties(URI.create("https://fx.test"), Duration.ofSeconds(3), TTL, FAILURE_TTL));
    }

    @Test
    void roundsTheProviderRateHalfEvenToEightDecimalsAndCachesIt() {
        when(provider.latest("JPY", "EUR"))
                .thenReturn(Optional.of(new ProviderRate(new BigDecimal("0.006183745"), "ECB", AS_OF)));

        SuggestedRate rate = service.suggest("JPY", "EUR").orElseThrow();

        assertThat(rate.rate().toDecimalString()).isEqualTo("0.00618374");   // ...745 → ...74 (half-even)
        assertThat(rate.rate().source().name()).isEqualTo("SUGGESTED");
        assertThat(rate.rate().asOf()).isEqualTo(AS_OF);
        assertThat(rate.provider()).isEqualTo("ECB");
        verify(cache).put("JPY", "EUR", rate, TTL);
    }

    @Test
    void smallRatesKeepEightDecimals() {
        when(provider.latest("IDR", "EUR"))
                .thenReturn(Optional.of(new ProviderRate(new BigDecimal("5.66e-05"), "ECB", AS_OF)));

        assertThat(service.suggest("IDR", "EUR").orElseThrow().rate().toDecimalString()).isEqualTo("0.00005660");
    }

    @Test
    void aRateThatRoundsToZeroIsNoSuggestion() {
        when(provider.latest("IDR", "BHD"))
                .thenReturn(Optional.of(new ProviderRate(new BigDecimal("0.000000004"), "ECB", AS_OF)));

        assertThat(service.suggest("IDR", "BHD")).isEmpty();
        verify(cache).put("IDR", "BHD", null, TTL);
    }

    @Test
    void anUnquotedPairIsCachedAsNoRate() {
        when(provider.latest("VND", "EUR")).thenReturn(Optional.empty());

        assertThat(service.suggest("VND", "EUR")).isEmpty();
        verify(cache).put("VND", "EUR", null, TTL);
    }

    @Test
    void aProviderFailureIsNoSuggestionRememberedBriefly() {
        when(provider.latest("USD", "EUR")).thenThrow(new FxProviderUnavailableException("down", null));

        assertThat(service.suggest("USD", "EUR")).isEmpty();
        verify(cache).putIfAbsent(eq("USD"), eq("EUR"), isNull(), eq(FAILURE_TTL));
    }

    @Test
    void aCacheHitDoesNotAskTheProvider() {
        SuggestedRate cached = new SuggestedRate("USD", "EUR",
                FxRate.suggested(new BigDecimal("0.92"), AS_OF), "ECB");
        when(cache.get("USD", "EUR")).thenReturn(Optional.of(new CachedSuggestion(cached)));
        when(cache.get("VND", "EUR")).thenReturn(Optional.of(new CachedSuggestion(null)));

        assertThat(service.suggest("USD", "EUR")).contains(cached);
        assertThat(service.suggest("VND", "EUR")).isEmpty();
        verify(provider, never()).latest(any(), any());
    }

    @Test
    void currenciesMustBeSupportedAndDifferent() {
        assertField(null, "EUR", "from");
        assertField("EUR", null, "to");
        assertField("eur", "USD", "from");
        assertField("EUR", "XXX", "to");
        assertField("DEM", "EUR", "from");
        assertField("EUR", "EUR", "to");
        verify(provider, never()).latest(any(), any());
    }

    private void assertField(String from, String to, String field) {
        assertThatThrownBy(() -> service.suggest(from, to))
                .isInstanceOfSatisfying(DomainException.class,
                        ex -> assertThat(ex.details().toString()).contains("field=" + field + ","));
    }
}
