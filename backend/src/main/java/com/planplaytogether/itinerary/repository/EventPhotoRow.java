package com.planplaytogether.itinerary.repository;

import java.time.Instant;
import java.util.UUID;

/** One {@code event_photos} row. */
public record EventPhotoRow(UUID id, UUID mediaId, UUID uploadedBy, Instant createdAt) {
}
