package com.planplaytogether.media.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.domain.MediaObject;
import com.planplaytogether.media.domain.MediaStatus;
import com.planplaytogether.media.repository.MediaDeletionRepository;
import com.planplaytogether.media.repository.MediaObjectRepository;
import com.planplaytogether.media.repository.MediaUploadRequestRepository;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Locale;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Uploads (contract §5): the client asks for a pre-signed PUT URL for {@code upload/<id>}, uploads the bytes straight
 * to the bucket, then calls {@code complete}. Completing checks the stored object against what was declared and copies
 * exactly those bytes (pinned by ETag) to {@code <kind>/<id>}, a key the client never had a PUT URL for — so the
 * content cannot be swapped after it was completed or attached (proofs of payment rely on that). The upload key is
 * queued for deletion.
 * <p>S3 calls run outside any database transaction: a slow S3 never holds a connection or a row lock.
 */
@Service
public class MediaUploadService {

    static final Set<String> CONTENT_TYPES = Set.of("image/jpeg", "image/png", "image/heic");
    static final Duration RATE_WINDOW = Duration.ofHours(1);

    private final MediaObjectRepository media;
    private final MediaUploadRequestRepository requests;
    private final MediaDeletionRepository deletions;
    private final ObjectStorage storage;
    private final S3Properties s3;
    private final MediaProperties properties;
    private final TransactionTemplate transaction;
    private final Clock clock;

    public MediaUploadService(MediaObjectRepository media, MediaUploadRequestRepository requests,
            MediaDeletionRepository deletions, ObjectStorage storage, S3Properties s3, MediaProperties properties,
            PlatformTransactionManager transactionManager, Clock clock) {
        this.media = media;
        this.requests = requests;
        this.deletions = deletions;
        this.storage = storage;
        this.s3 = s3;
        this.properties = properties;
        this.transaction = new TransactionTemplate(transactionManager);
        this.clock = clock;
    }

    public UploadTicketView requestUpload(UUID ownerId, MediaKind kind, String contentType, long sizeBytes) {
        if (!CONTENT_TYPES.contains(contentType)) {
            throw DomainException.invalidField("contentType", "must be one of " + String.join(", ", CONTENT_TYPES));
        }
        if (sizeBytes < 1 || sizeBytes > s3.maxImageBytes()) {
            throw DomainException.invalidField("sizeBytes", "must be 1–" + s3.maxImageBytes() + " bytes");
        }
        UUID id = UuidV7.generate();
        String uploadKey = "upload/" + id;
        transaction.executeWithoutResult(status -> {
            Instant now = clock.instant();
            requests.lockOwner(ownerId);
            Instant windowStart = now.minus(RATE_WINDOW);
            int limit = properties.uploadsPerHour();
            if (requests.countSince(ownerId, windowStart) >= limit) {
                Instant oldest = requests.nthNewestSince(ownerId, windowStart, limit).orElse(now);
                long retryAfter = Math.max(1, Duration.between(now, oldest.plus(RATE_WINDOW)).toSeconds());
                throw new DomainException(ErrorCode.RATE_LIMITED, "Too many uploads. Try again later.",
                        Map.of(DomainException.RETRY_AFTER_SECONDS, retryAfter));
            }
            requests.record(ownerId, now);
            media.save(new MediaObject(id, ownerId, kind, uploadKey, contentType, sizeBytes, now));
        });
        PresignedUpload upload = storage.presignUpload(uploadKey, contentType, sizeBytes);
        return new UploadTicketView(id, upload.url(), "PUT", upload.headers(), upload.expiresAt());
    }

    /** Idempotent: completing a READY upload again answers the same. Only the uploader may complete. */
    public MediaView complete(UUID ownerId, UUID mediaId) {
        MediaObject object = media.findByIdAndOwnerId(mediaId, ownerId).orElseThrow(MediaUploadService::notFound);
        if (object.getStatus() == MediaStatus.PENDING) {
            String uploadKey = object.getObjectKey();
            String finalKey = finalKey(object.getKind(), mediaId);
            StoredObject stored = storage.head(uploadKey).orElseThrow(() -> new DomainException(
                    ErrorCode.MEDIA_NOT_READY, "The file has not been uploaded yet."));
            if (stored.sizeBytes() != object.getSizeBytes() || !sameType(stored, object)
                    || !storage.copyIfUnchanged(uploadKey, stored.eTag(), finalKey)) {
                throw new DomainException(ErrorCode.MEDIA_NOT_READY,
                        "The uploaded file does not match the announced size or type. Upload it again.");
            }
            Integer updated = transaction.execute(status -> {
                int rows = media.markReady(mediaId, finalKey);
                if (rows == 1) {
                    deletions.queue(uploadKey);
                } else if (media.findById(mediaId).isEmpty()) {
                    deletions.queue(finalKey);   // removed by cleanup meanwhile: our copy is referenced by nothing
                }   // else a concurrent complete won and uses the same final key: leave it
                return rows;
            });
            if (updated == null || updated == 0) {
                object = media.findByIdAndOwnerId(mediaId, ownerId)
                        .filter(found -> found.getStatus() == MediaStatus.READY)
                        .orElseThrow(MediaUploadService::notFound);   // removed by cleanup meanwhile
                return view(object.getObjectKey(), mediaId);
            }
            return view(finalKey, mediaId);
        }
        return view(object.getObjectKey(), mediaId);
    }

    private MediaView view(String key, UUID mediaId) {
        return new MediaView(mediaId, MediaStatus.READY.name(), storage.presignDownload(key), null);
    }

    /** Compares the media type only ("image/png; charset=…" → "image/png"). */
    private static boolean sameType(StoredObject stored, MediaObject object) {
        return stored.contentType() != null
                && stored.contentType().split(";")[0].trim().toLowerCase(Locale.ROOT).equals(object.getContentType());
    }

    /** {@code <kind>/<id>}: no user data in keys; the id is random enough not to be guessed. */
    private static String finalKey(MediaKind kind, UUID id) {
        return kind.name().toLowerCase(Locale.ROOT).replace('_', '-') + "/" + id;
    }

    private static DomainException notFound() {
        return new DomainException(ErrorCode.MEDIA_NOT_FOUND, "This upload does not exist.");
    }
}
