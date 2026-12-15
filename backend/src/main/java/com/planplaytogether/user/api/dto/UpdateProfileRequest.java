package com.planplaytogether.user.api.dto;

import com.fasterxml.jackson.annotation.JsonSetter;
import jakarta.validation.constraints.Size;
import java.util.Optional;
import java.util.UUID;

/**
 * {@code PATCH /users/me} body with the contract's PATCH semantics. Jackson calls a setter only for properties
 * present in the JSON (also for an explicit {@code null}), so each getter returns:
 * {@code null} = absent (leave unchanged), {@code Optional.empty()} = JSON {@code null} (clear),
 * {@code Optional.of(v)} = set. A class rather than a record on purpose: record creators cannot tell "absent" from
 * {@code null} for {@code Optional} components. {@code @Size} here is only a cheap ceiling against huge bodies; the
 * real limits (in code points, after trimming) and character rules are applied in the service.
 */
public final class UpdateProfileRequest {

    private Optional<@Size(max = 2000) String> handle;
    private Optional<@Size(max = 2000) String> displayName;
    private Optional<@Size(max = 2000) String> bio;
    private Optional<@Size(max = 2000) String> paymentNote;
    private Optional<UUID> avatarMediaId;

    @JsonSetter("handle")
    void setHandle(String value) {
        handle = Optional.ofNullable(value);
    }

    @JsonSetter("displayName")
    void setDisplayName(String value) {
        displayName = Optional.ofNullable(value);
    }

    @JsonSetter("bio")
    void setBio(String value) {
        bio = Optional.ofNullable(value);
    }

    @JsonSetter("paymentNote")
    void setPaymentNote(String value) {
        paymentNote = Optional.ofNullable(value);
    }

    @JsonSetter("avatarMediaId")
    void setAvatarMediaId(UUID value) {
        avatarMediaId = Optional.ofNullable(value);
    }

    public Optional<String> handle() {
        return handle;
    }

    public Optional<String> displayName() {
        return displayName;
    }

    public Optional<String> bio() {
        return bio;
    }

    public Optional<String> paymentNote() {
        return paymentNote;
    }

    public Optional<UUID> avatarMediaId() {
        return avatarMediaId;
    }
}
