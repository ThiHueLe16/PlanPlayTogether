package com.planplaytogether.itinerary.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import com.planplaytogether.itinerary.ItineraryEventChanged;
import com.planplaytogether.itinerary.repository.EventPhotoRepository;
import com.planplaytogether.itinerary.repository.EventPhotoRow;
import com.planplaytogether.itinerary.repository.ItineraryEventRepository;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.user.UserAccounts;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Event photos (contract §7). Like every content write: plan {@code FOR SHARE} first, then the event ({@code FOR
 * SHARE}: an event being deleted waits or is gone). Photos never change the event's {@code version}.
 */
@Service
public class EventPhotoService {

    static final int MAX_PHOTOS_PER_EVENT = 200;

    private final ItineraryEventRepository events;
    private final EventPhotoRepository photos;
    private final PlanAccessGuard access;
    private final MediaLibrary media;
    private final UserAccounts users;
    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public EventPhotoService(ItineraryEventRepository events, EventPhotoRepository photos, PlanAccessGuard access,
            MediaLibrary media, UserAccounts users, ApplicationEventPublisher publisher, Clock clock) {
        this.events = events;
        this.photos = photos;
        this.access = access;
        this.media = media;
        this.users = users;
        this.publisher = publisher;
        this.clock = clock;
    }

    /** Any member, with their own READY {@code EVENT_PHOTO} upload. */
    @Transactional
    public EventPhotoView add(UUID eventId, UUID userId, UUID mediaId) {
        UUID planId = lockEvent(eventId, userId).planId();
        if (photos.countByEvent(eventId) >= MAX_PHOTOS_PER_EVENT) {
            throw DomainException.invalidField("mediaId",
                    "an event can have at most " + MAX_PHOTOS_PER_EVENT + " photos");
        }
        media.attach(mediaId, userId, MediaKind.EVENT_PHOTO, planId, "mediaId");
        UUID id = UuidV7.generate();
        Instant now = clock.instant().truncatedTo(ChronoUnit.MICROS);
        photos.insert(id, eventId, mediaId, userId, now);
        publisher.publishEvent(new ItineraryEventChanged(planId, eventId, userId));
        MediaUrls urls = media.urlsOf(List.of(mediaId)).get(mediaId);
        return new EventPhotoView(id, urls.url(), urls.thumbUrl(), users.summariesOf(List.of(userId)).get(userId), now);
    }

    /** The uploader or the plan OWNER; the file is deleted after commit. */
    @Transactional
    public void delete(UUID eventId, UUID photoId, UUID userId) {
        PlanAccess plan = lockEvent(eventId, userId);
        EventPhotoRow photo = photos.find(eventId, photoId)
                .orElseThrow(() -> new DomainException(ErrorCode.MEDIA_NOT_FOUND, "This photo does not exist."));
        if (!photo.uploadedBy().equals(userId) && !plan.isOwner()) {
            throw new DomainException(ErrorCode.FORBIDDEN,
                    "Only the person who added a photo or the plan owner can remove it.");
        }
        if (photos.delete(eventId, photoId).isPresent()) {   // a concurrent delete may have won
            media.release(List.of(photo.mediaId()));
            publisher.publishEvent(new ItineraryEventChanged(plan.planId(), eventId, userId));
        }
    }

    private PlanAccess lockEvent(UUID eventId, UUID userId) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        PlanAccess plan = access.lockForContentChange(planId, userId);
        events.lockActiveShared(eventId, planId).orElseThrow(EventService::notFound);
        return plan;
    }
}
