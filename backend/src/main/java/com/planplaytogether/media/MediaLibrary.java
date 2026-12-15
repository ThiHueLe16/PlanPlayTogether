package com.planplaytogether.media;

import java.util.Collection;
import java.util.Map;
import java.util.UUID;

/**
 * What other modules may do with uploads (exported; implemented in {@code media/service}). Media depends on no other
 * module: the modules that use media (user, plan, itinerary, expense, chat) call this.
 * <p>Lifecycle: {@code POST /media/uploads} → client PUTs the bytes → {@code complete} (READY) → {@link #attach} by
 * the module that stores the reference → {@link #release} when that reference goes away. S3 objects are deleted after
 * commit by {@code MediaCleanupJob} from the {@code media_deletions} outbox, so a rolled-back release deletes nothing.
 */
public interface MediaLibrary {

    /**
     * Attaches a READY upload of {@code ownerId} to its single use. Runs in the caller's transaction (one must be
     * active), which for plan media must hold {@code PlanAccessGuard.lockForContentChange} on {@code planId}.
     *
     * @param planId the plan the reference lives in; {@code null} only for {@link MediaKind#AVATAR}
     * @throws com.planplaytogether.common.error.DomainException {@code 404 MEDIA_NOT_FOUND} (unknown, someone
     *     else's, another kind or already attached) or {@code 422 MEDIA_NOT_READY} (upload not completed); both with
     *     {@code details.field} = {@code field}
     */
    void attach(UUID mediaId, UUID ownerId, MediaKind kind, UUID planId, String field);

    /** Pre-signed URLs of the given READY media objects; unknown or not-ready ids are absent. */
    Map<UUID, MediaUrls> urlsOf(Collection<UUID> mediaIds);

    /**
     * Removes the media objects; their S3 objects are deleted after commit. Every reference to them must already be
     * gone (flushed) in this transaction. Unknown ids are ignored.
     */
    void release(Collection<UUID> mediaIds);

    /**
     * For the plan purge, before {@code DELETE FROM plans}: queues the S3 objects of every media object of the plan;
     * the rows themselves go with the plan's cascade.
     */
    void releasePlanMedia(UUID planId);
}
