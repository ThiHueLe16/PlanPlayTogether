package com.planplaytogether.media.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.media.api.dto.RequestUploadRequest;
import com.planplaytogether.media.service.MediaUploadService;
import com.planplaytogether.media.service.MediaView;
import com.planplaytogether.media.service.UploadTicketView;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Uploads (contract §5). Not plan-scoped: an upload joins a plan when it is attached (photo, receipt, proof …). */
@RestController
@RequestMapping("/api/v1/media")
public class MediaController {

    private final MediaUploadService uploads;

    public MediaController(MediaUploadService uploads) {
        this.uploads = uploads;
    }

    @PostMapping("/uploads")
    @ResponseStatus(HttpStatus.CREATED)
    public UploadTicketView requestUpload(@AuthenticationPrincipal CurrentUser currentUser,
            @Valid @RequestBody RequestUploadRequest request) {
        return uploads.requestUpload(currentUser.id(), request.kind(), request.contentType(), request.sizeBytes());
    }

    @PostMapping("/{mediaId}/complete")
    public MediaView complete(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID mediaId) {
        return uploads.complete(currentUser.id(), mediaId);
    }
}
