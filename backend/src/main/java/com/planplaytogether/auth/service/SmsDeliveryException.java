package com.planplaytogether.auth.service;

/**
 * The SMS could not be handed to the provider (network error, timeout, provider error or misconfiguration); trying
 * again later may work. The message never contains the number or the text.
 */
public class SmsDeliveryException extends RuntimeException {

    public SmsDeliveryException(String message) {
        super(message);
    }
}
