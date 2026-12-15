package com.planplaytogether.media;

import com.fasterxml.jackson.annotation.JsonInclude;

/**
 * Short-lived pre-signed GET URLs of a READY media object (contract §2: 15 min, clients must not persist them).
 * {@code thumbUrl} is null until thumbnails exist.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record MediaUrls(String url, String thumbUrl) {
}
