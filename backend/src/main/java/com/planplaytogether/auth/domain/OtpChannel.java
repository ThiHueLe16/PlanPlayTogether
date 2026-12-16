package com.planplaytogether.auth.domain;

/** How a one-time code is delivered. EMAIL challenges also carry a magic link. */
public enum OtpChannel {
    EMAIL,
    SMS
}
