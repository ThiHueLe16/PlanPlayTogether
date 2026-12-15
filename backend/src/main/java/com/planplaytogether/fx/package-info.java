/**
 * Suggested exchange rates from an external provider, cached in Redis. Rates are suggestions only; expenses snapshot the rate actually used.
 */
@ApplicationModule(displayName = "FX")
package com.planplaytogether.fx;

import org.springframework.modulith.ApplicationModule;
