package com.planplaytogether.media.domain;

import com.planplaytogether.media.MediaKind;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.hibernate.annotations.DynamicUpdate;

/**
 * An uploaded file (table {@code media_objects}): where it lives in the bucket ({@code objectKey}), what the client
 * declared (content type, size — checked against the stored object on {@code complete}) and its lifecycle.
 */
@Entity
@DynamicUpdate
@Table(name = "media_objects")
public class MediaObject {

    @Id
    private UUID id;

    @Column(name = "owner_id", nullable = false, updatable = false)
    private UUID ownerId;

    @Column(name = "plan_id")
    private UUID planId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 20, updatable = false)
    private MediaKind kind;

    /** {@code upload/<id>} while PENDING (the client holds a PUT URL for it); {@code <kind>/<id>} once READY. */
    @Column(name = "object_key", nullable = false, length = 512)
    private String objectKey;

    @Column(name = "content_type", nullable = false, length = 100, updatable = false)
    private String contentType;

    @Column(name = "size_bytes", nullable = false, updatable = false)
    private long sizeBytes;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private MediaStatus status;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "attached_at")
    private Instant attachedAt;

    protected MediaObject() {
    }

    public MediaObject(UUID id, UUID ownerId, MediaKind kind, String objectKey, String contentType, long sizeBytes,
            Instant now) {
        this.id = id;
        this.ownerId = ownerId;
        this.kind = kind;
        this.objectKey = objectKey;
        this.contentType = contentType;
        this.sizeBytes = sizeBytes;
        this.status = MediaStatus.PENDING;
        this.createdAt = now.truncatedTo(ChronoUnit.MICROS);
    }

    public void attach(UUID planId, Instant now) {
        this.planId = planId;
        this.attachedAt = now;
    }

    public boolean isAttached() {
        return attachedAt != null;
    }

    public UUID getId() {
        return id;
    }

    public UUID getOwnerId() {
        return ownerId;
    }

    public MediaKind getKind() {
        return kind;
    }

    public String getObjectKey() {
        return objectKey;
    }

    public String getContentType() {
        return contentType;
    }

    public long getSizeBytes() {
        return sizeBytes;
    }

    public MediaStatus getStatus() {
        return status;
    }
}
