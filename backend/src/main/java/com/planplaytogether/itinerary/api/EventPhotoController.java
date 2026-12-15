package com.planplaytogether.itinerary.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.itinerary.api.dto.AddPhotoRequest;
import com.planplaytogether.itinerary.service.EventPhotoService;
import com.planplaytogether.itinerary.service.EventPhotoView;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** An event's photos (contract §7); they are listed in {@code EventDetail}. */
@RestController
@RequestMapping("/api/v1/events/{eventId}/photos")
public class EventPhotoController {

    private final EventPhotoService photos;

    public EventPhotoController(EventPhotoService photos) {
        this.photos = photos;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public EventPhotoView add(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId,
            @Valid @RequestBody AddPhotoRequest request) {
        return photos.add(eventId, currentUser.id(), request.mediaId());
    }

    @DeleteMapping("/{photoId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID eventId,
            @PathVariable UUID photoId) {
        photos.delete(eventId, photoId, currentUser.id());
    }
}
