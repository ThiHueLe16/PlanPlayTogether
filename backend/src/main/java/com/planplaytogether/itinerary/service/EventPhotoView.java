package com.planplaytogether.itinerary.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.planplaytogether.user.UserSummary;
import java.time.Instant;
import java.util.UUID;

/** An event photo (contract §7): pre-signed URLs (15 min); {@code thumbUrl} once thumbnails exist. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record EventPhotoView(UUID id, String url, String thumbUrl, UserSummary uploadedBy, Instant createdAt) {
}
