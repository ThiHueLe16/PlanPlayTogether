package com.planplaytogether.notification.domain;

/** Which APNs host a device's token belongs to: development builds use the sandbox. */
public enum PushEnvironment {
    SANDBOX, PRODUCTION
}
