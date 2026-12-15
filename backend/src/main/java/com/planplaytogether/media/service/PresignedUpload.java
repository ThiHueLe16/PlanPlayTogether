package com.planplaytogether.media.service;

import java.time.Instant;
import java.util.Map;

/** Where and how the client PUTs the bytes: every header in {@code headers} must be sent exactly. */
public record PresignedUpload(String url, Map<String, String> headers, Instant expiresAt) {
}
