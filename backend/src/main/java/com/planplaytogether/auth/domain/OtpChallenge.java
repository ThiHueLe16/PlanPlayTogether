package com.planplaytogether.auth.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;
import org.hibernate.annotations.UuidGenerator;

/**
 * One sign-in attempt (table {@code otp_challenges}): a 6-digit code stored only as a BCrypt hash, plus for email a
 * magic-link token stored only as a SHA-256 hash. Attempts and consumption are changed with atomic UPDATEs in the
 * repository so parallel guesses cannot exceed the attempt limit and a challenge signs in at most once.
 */
@Entity
@Table(name = "otp_challenges")
public class OtpChallenge {

    @Id
    @GeneratedValue
    @UuidGenerator(style = UuidGenerator.Style.VERSION_7)
    private UUID id;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private OtpChannel channel;

    @Column(nullable = false, length = 320)
    private String identifier;

    @Column(name = "code_hash", nullable = false, length = 100)
    private String codeHash;

    @Column(name = "magic_token_hash", length = 100)
    private String magicTokenHash;

    @Column(nullable = false)
    private int attempts;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "consumed_at")
    private Instant consumedAt;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    protected OtpChallenge() {
        // for JPA
    }

    public OtpChallenge(OtpChannel channel, String identifier, String codeHash, String magicTokenHash,
            Instant createdAt, Instant expiresAt) {
        this.channel = channel;
        this.identifier = identifier;
        this.codeHash = codeHash;
        this.magicTokenHash = magicTokenHash;
        this.createdAt = createdAt;
        this.expiresAt = expiresAt;
    }

    public boolean isConsumed() {
        return consumedAt != null;
    }

    public boolean isExpiredAt(Instant now) {
        return !now.isBefore(expiresAt);
    }

    public UUID getId() {
        return id;
    }

    public OtpChannel getChannel() {
        return channel;
    }

    public String getIdentifier() {
        return identifier;
    }

    public String getCodeHash() {
        return codeHash;
    }

    public int getAttempts() {
        return attempts;
    }

    public Instant getExpiresAt() {
        return expiresAt;
    }
}
