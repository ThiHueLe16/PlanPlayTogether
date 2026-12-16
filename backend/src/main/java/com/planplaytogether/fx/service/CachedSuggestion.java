package com.planplaytogether.fx.service;

/** A cache hit: {@code rate} null means "known to have no rate right now" (answered with 204). */
public record CachedSuggestion(SuggestedRate rate) {
}
