package com.planplaytogether.fx.service;

import java.util.Optional;

/** An external source of exchange rates (swappable; see {@link FrankfurterFxRateProvider}). */
public interface FxRateProvider {

    /**
     * The latest rate from {@code from} to {@code to}; empty if the provider does not quote this pair.
     *
     * @throws FxProviderUnavailableException when the provider cannot be reached or answers with an error
     */
    Optional<ProviderRate> latest(String from, String to);
}
