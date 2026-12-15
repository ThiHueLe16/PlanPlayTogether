package com.planplaytogether.media.api.dto;

import com.planplaytogether.media.MediaKind;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Positive;
import jakarta.validation.constraints.Size;

/** {@code POST /media/uploads}; the allowed content types and the size cap are checked by the service. */
public record RequestUploadRequest(
        @NotNull MediaKind kind,
        @NotNull @Size(max = 100) String contentType,
        @NotNull @Positive Long sizeBytes) {
}
