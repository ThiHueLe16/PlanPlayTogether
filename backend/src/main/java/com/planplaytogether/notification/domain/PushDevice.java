package com.planplaytogether.notification.domain;

/** A registered device. {@link #toString} hides the token (never log it). */
public record PushDevice(String token, PushEnvironment environment) {

    @Override
    public String toString() {
        return "PushDevice[" + environment + "]";
    }
}
