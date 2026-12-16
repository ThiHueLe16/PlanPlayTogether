package com.planplaytogether.fx.api.dto;

import com.planplaytogether.fx.service.SuggestedRate;
import java.time.Instant;

/** {@code {"from", "to", "rate": "0.00620000", "source": "ECB", "asOf"}}; {@code rate} is a decimal string. */
public record SuggestedRateResponse(String from, String to, String rate, String source, Instant asOf) {

    public static SuggestedRateResponse from(SuggestedRate rate) {
        return new SuggestedRateResponse(rate.from(), rate.to(), rate.rate().toDecimalString(), rate.provider(),
                rate.rate().asOf());
    }
}
