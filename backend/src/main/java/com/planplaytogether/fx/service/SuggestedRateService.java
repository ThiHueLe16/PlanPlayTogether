package com.planplaytogether.fx.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.money.FxRate;
import java.util.Optional;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * {@code GET /fx/suggested-rate} (contract §8): a <i>suggestion</i> to prefill the expense form; expenses store the
 * rate the user actually confirmed and never read this again. Empty (→ 204) when the provider does not quote the
 * pair, is unreachable, or the rate rounds to 0 at 8 decimals — the client then shows an empty, editable field.
 * Answers are cached for {@code ppt.fx.cache-ttl}; provider failures for {@code ppt.fx.failure-cache-ttl}, so an
 * outage does not cost every request a timeout.
 */
@Service
public class SuggestedRateService {

    private static final Logger log = LoggerFactory.getLogger(SuggestedRateService.class);

    private final FxRateProvider provider;
    private final FxRateCache cache;
    private final FxProperties properties;

    public SuggestedRateService(FxRateProvider provider, FxRateCache cache, FxProperties properties) {
        this.provider = provider;
        this.cache = cache;
        this.properties = properties;
    }

    public Optional<SuggestedRate> suggest(String from, String to) {
        requireCurrency(from, "from");
        requireCurrency(to, "to");
        if (from.equals(to)) {
            throw DomainException.invalidField("to", "must differ from 'from' (same currency needs no rate)");
        }
        Optional<CachedSuggestion> cached = cache.get(from, to);
        if (cached.isPresent()) {
            return Optional.ofNullable(cached.get().rate());
        }
        try {
            SuggestedRate rate = provider.latest(from, to).flatMap(raw -> storable(from, to, raw)).orElse(null);
            cache.put(from, to, rate, properties.cacheTtl());
            return Optional.ofNullable(rate);
        } catch (FxProviderUnavailableException ex) {
            log.warn("FX provider unavailable for {}->{}: {}", from, to, ex.getMessage());
            cache.putIfAbsent(from, to, null, properties.failureCacheTtl());   // never hides a fresh rate
            return Optional.empty();
        }
    }

    /** Rounded HALF_EVEN to 8 decimals; a rate that rounds to 0 (or is out of range) is no suggestion. */
    private static Optional<SuggestedRate> storable(String from, String to, ProviderRate raw) {
        try {
            FxRate rate = FxRate.fromProvider(raw.rate(), raw.asOf());
            return Optional.of(new SuggestedRate(from, to, rate, raw.source()));
        } catch (DomainException ex) {
            return Optional.empty();
        }
    }

    private static void requireCurrency(String code, String field) {
        if (code == null || !CurrencyMinorUnits.supportedCodes().contains(code)) {
            throw DomainException.invalidField(field, "must be a supported currency code, e.g. EUR");
        }
    }
}
