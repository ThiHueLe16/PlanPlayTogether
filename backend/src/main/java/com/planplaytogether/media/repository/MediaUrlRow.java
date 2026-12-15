package com.planplaytogether.media.repository;

import java.util.UUID;

/** A READY media object's id and bucket key, for signing download URLs. */
public record MediaUrlRow(UUID id, String objectKey) {
}
