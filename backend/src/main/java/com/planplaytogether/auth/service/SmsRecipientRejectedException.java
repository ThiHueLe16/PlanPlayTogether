package com.planplaytogether.auth.service;

/**
 * The provider refused the recipient (not a valid or mobile number, unsubscribed, a region we cannot send to): asking
 * again will not help, the user has to use another number or email. The message never contains the number.
 */
public class SmsRecipientRejectedException extends RuntimeException {

    public SmsRecipientRejectedException(String message) {
        super(message);
    }
}
