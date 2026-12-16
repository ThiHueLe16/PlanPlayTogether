package com.planplaytogether.fx.service;

/** The rate provider could not answer (network error, timeout, 5xx, unreadable body). */
public class FxProviderUnavailableException extends RuntimeException {

    public FxProviderUnavailableException(String message, Throwable cause) {
        super(message, cause);
    }
}
