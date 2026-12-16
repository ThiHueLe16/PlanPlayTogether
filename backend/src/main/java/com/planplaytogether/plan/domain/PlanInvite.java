package com.planplaytogether.plan.domain;

import org.hibernate.annotations.DynamicUpdate;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;
import org.hibernate.annotations.UuidGenerator;

/**
 * An invite to a plan (table {@code plan_invites}): reachable by URL token (stored only as SHA-256) or by 8-char
 * join code. Uses are counted with an atomic UPDATE in the repository so {@code max_uses} holds under concurrency.
 * {@code created_at} is set from the application clock because it is compared with {@code plan_members.left_at}
 * (a REMOVED member may only rejoin through an invite created after their removal).
 */
@Entity
@DynamicUpdate
@Table(name = "plan_invites")
public class PlanInvite {

    @Id
    @GeneratedValue
    @UuidGenerator(style = UuidGenerator.Style.VERSION_7)
    private UUID id;

    @Column(name = "plan_id", nullable = false, updatable = false)
    private UUID planId;

    @Column(name = "token_hash", nullable = false, length = 100)
    private String tokenHash;

    @Column(name = "join_code", nullable = false, length = 8)
    private String joinCode;

    @Column(name = "created_by", nullable = false, updatable = false)
    private UUID createdBy;

    @Column(name = "expires_at", nullable = false)
    private Instant expiresAt;

    @Column(name = "max_uses")
    private Integer maxUses;

    @Column(name = "use_count", nullable = false)
    private int useCount;

    @Column(name = "revoked_at")
    private Instant revokedAt;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    protected PlanInvite() {
        // for JPA
    }

    public PlanInvite(UUID planId, String tokenHash, String joinCode, UUID createdBy, Instant createdAt,
            Instant expiresAt, Integer maxUses) {
        this.planId = planId;
        this.tokenHash = tokenHash;
        this.joinCode = joinCode;
        this.createdBy = createdBy;
        this.createdAt = createdAt;
        this.expiresAt = expiresAt;
        this.maxUses = maxUses;
    }

    public void revoke(Instant now) {
        if (revokedAt == null) {
            revokedAt = now;
        }
    }

    public boolean isRevoked() {
        return revokedAt != null;
    }

    /** Expired or all uses taken: both answer {@code 410 INVITE_EXPIRED}. */
    public boolean isUsedUpOrExpiredAt(Instant now) {
        return !now.isBefore(expiresAt) || (maxUses != null && useCount >= maxUses);
    }

    public UUID getId() {
        return id;
    }

    public UUID getPlanId() {
        return planId;
    }

    public String getJoinCode() {
        return joinCode;
    }

    public UUID getCreatedBy() {
        return createdBy;
    }

    public Instant getExpiresAt() {
        return expiresAt;
    }

    public Integer getMaxUses() {
        return maxUses;
    }

    public int getUseCount() {
        return useCount;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }
}
