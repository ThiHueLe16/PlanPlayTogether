package com.planplaytogether.media.service;

import java.time.Instant;
import java.util.Map;
import java.util.UUID;

/** {@code 201} answer of {@code POST /media/uploads}: PUT the bytes to {@code uploadUrl} with these headers. */
public record UploadTicketView(UUID mediaId, String uploadUrl, String method, Map<String, String> headers,
        Instant expiresAt) {
}
