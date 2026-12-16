package com.planplaytogether.fx.service;

import java.math.BigDecimal;
import java.time.Instant;

/** A rate as the provider published it: 1 {@code from} (major unit) = {@code rate} {@code to}, unrounded. */
public record ProviderRate(BigDecimal rate, String source, Instant asOf) {
}
