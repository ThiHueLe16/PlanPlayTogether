package com.planplaytogether.fx.service;

import com.fasterxml.jackson.annotation.JsonIgnoreProperties;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.util.Map;

/**
 * Body of Frankfurter's {@code GET /latest?base=JPY&symbols=EUR}:
 * {@code {"amount":1.0,"base":"JPY","date":"2026-12-15","rates":{"EUR":0.0062}}}. Rates bind to {@link BigDecimal}
 * straight from the JSON text, so no binary floating point is involved.
 */
@JsonIgnoreProperties(ignoreUnknown = true)
public record FrankfurterResponse(BigDecimal amount, String base, LocalDate date, Map<String, BigDecimal> rates) {
}
