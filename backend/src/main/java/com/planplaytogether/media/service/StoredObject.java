package com.planplaytogether.media.service;

/** What the bucket holds under a key (HEAD); {@code eTag} pins exactly these bytes for a copy. */
public record StoredObject(long sizeBytes, String contentType, String eTag) {
}
