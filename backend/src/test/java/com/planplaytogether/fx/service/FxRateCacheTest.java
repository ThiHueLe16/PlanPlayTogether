package com.planplaytogether.fx.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.common.money.FxRate;
import java.math.BigDecimal;
import java.time.Duration;
import java.time.Instant;
import org.junit.jupiter.api.Test;
import org.springframework.data.redis.RedisConnectionFailureException;
import org.springframework.data.redis.core.StringRedisTemplate;
import org.springframework.data.redis.core.ValueOperations;

class FxRateCacheTest {

    private static final Instant AS_OF = Instant.parse("2026-12-15T15:00:00Z");
    private static final Duration TTL = Duration.ofHours(1);

    @SuppressWarnings("unchecked")
    private final ValueOperations<String, String> values = mock(ValueOperations.class);
    private final StringRedisTemplate redis = mock(StringRedisTemplate.class);
    private final FxRateCache cache = new FxRateCache(redis);

    FxRateCacheTest() {
        when(redis.opsForValue()).thenReturn(values);
    }

    @Test
    void aRateRoundTrips() {
        SuggestedRate rate = new SuggestedRate("JPY", "EUR",
                FxRate.suggested(new BigDecimal("0.00618374"), AS_OF), "ECB");
        cache.put("JPY", "EUR", rate, TTL);
        verify(values).set("fx:rate:JPY:EUR", "0.00618374|ECB|" + AS_OF.toEpochMilli(), TTL);

        when(values.get("fx:rate:JPY:EUR")).thenReturn("0.00618374|ECB|" + AS_OF.toEpochMilli());
        assertThat(cache.get("JPY", "EUR")).hasValueSatisfying(hit -> assertThat(hit.rate()).isEqualTo(rate));
    }

    @Test
    void noRateRoundTrips() {
        cache.put("VND", "EUR", null, TTL);
        verify(values).set("fx:rate:VND:EUR", "-", TTL);

        when(values.get("fx:rate:VND:EUR")).thenReturn("-");
        assertThat(cache.get("VND", "EUR")).hasValueSatisfying(hit -> assertThat(hit.rate()).isNull());
    }

    @Test
    void theFailureMarkerIsOnlySetIfNothingIsCached() {
        cache.putIfAbsent("USD", "EUR", null, Duration.ofMinutes(1));
        verify(values).setIfAbsent("fx:rate:USD:EUR", "-", Duration.ofMinutes(1));
    }

    @Test
    void unreadableEntriesAreMisses() {
        when(values.get("fx:rate:A:B")).thenReturn("garbage");
        when(values.get("fx:rate:C:D")).thenReturn("x|ECB|y");
        when(values.get("fx:rate:E:F")).thenReturn("0|ECB|1");   // a rate of 0 is not a valid FxRate

        assertThat(cache.get("A", "B")).isEmpty();
        assertThat(cache.get("C", "D")).isEmpty();
        assertThat(cache.get("E", "F")).isEmpty();
    }

    @Test
    void redisFailuresAreMissesAndSkippedWrites() {
        RedisConnectionFailureException down = new RedisConnectionFailureException("down");
        when(values.get(any())).thenThrow(down);
        when(values.setIfAbsent(any(), any(), any(Duration.class))).thenThrow(down);
        org.mockito.Mockito.doThrow(down).when(values).set(any(), any(), any(Duration.class));

        assertThat(cache.get("JPY", "EUR")).isEmpty();
        cache.put("JPY", "EUR", null, TTL);
        cache.putIfAbsent("JPY", "EUR", null, TTL);
    }
}
