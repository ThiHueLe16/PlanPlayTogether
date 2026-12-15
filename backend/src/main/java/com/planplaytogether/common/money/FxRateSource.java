package com.planplaytogether.common.money;

/** Where the rate stored on an expense came from (column {@code expenses.fx_rate_source}). */
public enum FxRateSource {
    /** Same currency as the plan: rate is exactly 1. */
    NONE,
    /** The user kept the rate the app fetched (provider rate, dated by {@code asOf}). */
    SUGGESTED,
    /** The user typed or edited the rate. */
    MANUAL
}
