package com.planplaytogether.media.service;

import java.util.HashSet;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import org.springframework.stereotype.Component;
import software.amazon.awssdk.services.s3.S3Client;
import software.amazon.awssdk.services.s3.model.Delete;
import software.amazon.awssdk.services.s3.model.DeleteObjectsResponse;
import software.amazon.awssdk.services.s3.model.HeadObjectResponse;
import software.amazon.awssdk.services.s3.model.NoSuchKeyException;
import software.amazon.awssdk.services.s3.model.ObjectIdentifier;
import software.amazon.awssdk.services.s3.model.S3Error;
import software.amazon.awssdk.services.s3.model.S3Exception;
import software.amazon.awssdk.services.s3.presigner.S3Presigner;
import software.amazon.awssdk.services.s3.presigner.model.PresignedPutObjectRequest;

/**
 * The bucket, as the media module needs it. Pre-signing is local computation (no network call), so download URLs can
 * be signed per response. Never log the URLs: they grant access.
 */
@Component
public class ObjectStorage {

    private final S3Client s3;
    private final S3Presigner presigner;
    private final S3Properties properties;

    public ObjectStorage(S3Client s3, S3Presigner presigner, S3Properties properties) {
        this.s3 = s3;
        this.presigner = presigner;
        this.properties = properties;
    }

    /** A PUT URL that only accepts exactly this content type and length. */
    public PresignedUpload presignUpload(String key, String contentType, long sizeBytes) {
        PresignedPutObjectRequest presigned = presigner.presignPutObject(request -> request
                .signatureDuration(properties.uploadUrlTtl())
                .putObjectRequest(put -> put.bucket(properties.bucket()).key(key)
                        .contentType(contentType).contentLength(sizeBytes)));
        Map<String, String> headers = new LinkedHashMap<>();
        headers.put("Content-Type", contentType);
        headers.put("Content-Length", Long.toString(sizeBytes));
        return new PresignedUpload(presigned.url().toString(), headers, presigned.expiration());
    }

    public String presignDownload(String key) {
        return presigner.presignGetObject(request -> request
                .signatureDuration(properties.downloadUrlTtl())
                .getObjectRequest(get -> get.bucket(properties.bucket()).key(key)))
                .url().toString();
    }

    public Optional<StoredObject> head(String key) {
        try {
            HeadObjectResponse head = s3.headObject(request -> request.bucket(properties.bucket()).key(key));
            return Optional.of(new StoredObject(head.contentLength(), head.contentType(), head.eTag()));
        } catch (NoSuchKeyException missing) {
            return Optional.empty();
        } catch (S3Exception ex) {
            if (ex.statusCode() == 404) {
                return Optional.empty();
            }
            throw ex;
        }
    }

    /**
     * Server-side copy of exactly the bytes with {@code eTag} (the ones that were checked).
     *
     * @return false if the source changed or vanished since it was checked
     */
    public boolean copyIfUnchanged(String fromKey, String eTag, String toKey) {
        try {
            s3.copyObject(request -> request.sourceBucket(properties.bucket()).sourceKey(fromKey)
                    .destinationBucket(properties.bucket()).destinationKey(toKey).copySourceIfMatch(eTag));
            return true;
        } catch (S3Exception ex) {
            if (ex.statusCode() == 412 || ex.statusCode() == 404) {
                return false;
            }
            throw ex;
        }
    }

    /**
     * Deletes the objects (at most 1000); a key that no longer exists counts as deleted.
     *
     * @return the keys S3 could not delete (retry later)
     */
    public Set<String> delete(List<String> keys) {
        if (keys.isEmpty()) {
            return Set.of();
        }
        DeleteObjectsResponse response = s3.deleteObjects(request -> request.bucket(properties.bucket())
                .delete(Delete.builder().quiet(true)
                        .objects(keys.stream().map(key -> ObjectIdentifier.builder().key(key).build()).toList())
                        .build()));
        Set<String> failed = new HashSet<>();
        for (S3Error error : response.errors()) {
            if (!"NoSuchKey".equals(error.code())) {
                failed.add(error.key());
            }
        }
        return failed;
    }
}
