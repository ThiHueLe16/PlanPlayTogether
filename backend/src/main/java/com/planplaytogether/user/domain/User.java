package com.planplaytogether.user.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/**
 * A person using the app (table {@code users}). Created on first sign-in with only an email or phone; handle and
 * display name are filled in during profile setup. Write model only — reads use projections.
 */
@Entity
@Table(name = "users")
public class User {

    @Id
    private UUID id;

    @Column(columnDefinition = "citext")
    private String email;

    @Column(name = "phone_e164", length = 16)
    private String phoneE164;

    @Column(columnDefinition = "citext")
    private String handle;

    @Column(name = "display_name", length = 60)
    private String displayName;

    @Column(name = "avatar_media_id")
    private UUID avatarMediaId;

    /** REGULAR or GUEST (V14); set by the insert queries only. */
    @Column(nullable = false, length = 8, insertable = false, updatable = false)
    private String kind;

    @Column(length = 280)
    private String bio;

    @Column(name = "payment_note", length = 200)
    private String paymentNote;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected User() {
        // for JPA
    }

    /** @param handle already normalized (lower-case, valid format); uniqueness is enforced by the database. */
    public void changeHandle(String handle, Instant now) {
        this.handle = handle;
        this.updatedAt = now;
    }

    public void changeDisplayName(String displayName, Instant now) {
        this.displayName = displayName;
        this.updatedAt = now;
    }

    /** @param bio null clears it */
    public void changeBio(String bio, Instant now) {
        this.bio = bio;
        this.updatedAt = now;
    }

    /** @param paymentNote null clears it */
    public void changePaymentNote(String paymentNote, Instant now) {
        this.paymentNote = paymentNote;
        this.updatedAt = now;
    }

    /** {@code null} removes the avatar. */
    public void changeAvatar(UUID avatarMediaId, Instant now) {
        this.avatarMediaId = avatarMediaId;
        this.updatedAt = now;
    }

    public UUID getId() {
        return id;
    }

    public String getEmail() {
        return email;
    }

    public String getPhoneE164() {
        return phoneE164;
    }

    public String getHandle() {
        return handle;
    }

    public String getDisplayName() {
        return displayName;
    }

    public UUID getAvatarMediaId() {
        return avatarMediaId;
    }

    public String getBio() {
        return bio;
    }

    public String getPaymentNote() {
        return paymentNote;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }
}
