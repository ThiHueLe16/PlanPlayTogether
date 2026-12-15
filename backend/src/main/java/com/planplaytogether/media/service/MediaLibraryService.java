package com.planplaytogether.media.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.media.domain.MediaObject;
import com.planplaytogether.media.domain.MediaStatus;
import com.planplaytogether.media.repository.MediaDeletionRepository;
import com.planplaytogether.media.repository.MediaObjectRepository;
import com.planplaytogether.media.repository.MediaUrlRow;
import java.time.Clock;
import java.util.Collection;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Propagation;
import org.springframework.transaction.annotation.Transactional;

@Service
public class MediaLibraryService implements MediaLibrary {

    private final MediaObjectRepository media;
    private final MediaDeletionRepository deletions;
    private final ObjectStorage storage;
    private final Clock clock;

    public MediaLibraryService(MediaObjectRepository media, MediaDeletionRepository deletions, ObjectStorage storage,
            Clock clock) {
        this.media = media;
        this.deletions = deletions;
        this.storage = storage;
        this.clock = clock;
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void attach(UUID mediaId, UUID ownerId, MediaKind kind, UUID planId, String field) {
        if ((kind == MediaKind.AVATAR) != (planId == null)) {
            throw new IllegalArgumentException("Avatars have no plan; every other kind belongs to one");
        }
        MediaObject object = media.findForUpdate(mediaId)
                .filter(found -> found.getOwnerId().equals(ownerId) && found.getKind() == kind
                        && !found.isAttached())
                .orElseThrow(() -> new DomainException(ErrorCode.MEDIA_NOT_FOUND,
                        "This upload does not exist or is already in use.", Map.of("field", field)));
        if (object.getStatus() != MediaStatus.READY) {
            throw new DomainException(ErrorCode.MEDIA_NOT_READY, "This upload is not finished yet.",
                    Map.of("field", field));
        }
        object.attach(planId, clock.instant());
        media.flush();   // before the caller's reference row is written
    }

    @Override
    @Transactional(readOnly = true)
    public Map<UUID, MediaUrls> urlsOf(Collection<UUID> mediaIds) {
        Map<UUID, MediaUrls> urls = new HashMap<>();
        if (!mediaIds.isEmpty()) {
            for (MediaUrlRow row : media.findReady(mediaIds)) {
                urls.put(row.id(), new MediaUrls(storage.presignDownload(row.objectKey()), null));
            }
        }
        return urls;
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void release(Collection<UUID> mediaIds) {
        deletions.release(mediaIds);
    }

    @Override
    @Transactional(propagation = Propagation.MANDATORY)
    public void releasePlanMedia(UUID planId) {
        deletions.queuePlan(planId);
    }
}
