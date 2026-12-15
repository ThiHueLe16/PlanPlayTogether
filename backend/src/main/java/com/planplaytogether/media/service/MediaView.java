package com.planplaytogether.media.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.UUID;

/** Answer of {@code POST /media/{mediaId}/complete}; {@code thumbUrl} once thumbnails exist. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record MediaView(UUID mediaId, String status, String url, String thumbUrl) {
}
