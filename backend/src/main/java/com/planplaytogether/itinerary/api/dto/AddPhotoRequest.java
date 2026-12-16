package com.planplaytogether.itinerary.api.dto;

import jakarta.validation.constraints.NotNull;
import java.util.UUID;

/** {@code POST /events/{eventId}/photos}: a READY {@code EVENT_PHOTO} upload of the caller. */
public record AddPhotoRequest(@NotNull UUID mediaId) {
}
