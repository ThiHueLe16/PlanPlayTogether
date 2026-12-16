package com.planplaytogether.fx.service;

import com.planplaytogether.common.money.FxRate;

/**
 * A suggestion for {@code from → to}: {@code rate} is already storable (8 decimals, HALF_EVEN, source SUGGESTED,
 * {@code asOf} = the provider's date); {@code provider} names where it came from (e.g. "ECB").
 */
public record SuggestedRate(String from, String to, FxRate rate, String provider) {
}
