package com.planplaytogether.plan.domain;

import org.hibernate.annotations.DynamicUpdate;
import com.planplaytogether.plan.PlanRole;
import jakarta.persistence.Column;
import jakarta.persistence.EmbeddedId;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.PostLoad;
import jakarta.persistence.PostPersist;
import jakarta.persistence.Table;
import jakarta.persistence.Transient;
import java.time.Instant;
import java.util.UUID;
import org.springframework.data.domain.Persistable;

/**
 * A user's membership in a plan (table {@code plan_members}). Never deleted: leaving or removal only changes the
 * status (CHECK {@code plan_members_left_state}: ACTIVE ⇔ {@code left_at} is null). Implements {@link Persistable}
 * because the key is assigned, so {@code save} inserts directly instead of select-then-merge.
 */
@Entity
@DynamicUpdate
@Table(name = "plan_members")
public class PlanMember implements Persistable<PlanMemberKey> {

    @EmbeddedId
    private PlanMemberKey key;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private PlanRole role;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 10)
    private MemberStatus status;

    @Column(name = "joined_at", nullable = false)
    private Instant joinedAt;

    @Column(name = "left_at")
    private Instant leftAt;

    /** Set only for a guest: who added them (V14). */
    @Column(name = "added_by", updatable = false)
    private UUID addedBy;

    @Transient
    private boolean newEntity;

    protected PlanMember() {
        // for JPA
    }

    public static PlanMember join(UUID planId, UUID userId, PlanRole role, Instant now) {
        PlanMember member = new PlanMember();
        member.key = new PlanMemberKey(planId, userId);
        member.role = role;
        member.status = MemberStatus.ACTIVE;
        member.joinedAt = now;
        member.newEntity = true;
        return member;
    }

    /** A guest (a person without an account yet) added by {@code addedBy}. */
    public static PlanMember addGuest(UUID planId, UUID guestId, UUID addedBy, Instant now) {
        PlanMember member = join(planId, guestId, PlanRole.MEMBER, now);
        member.addedBy = addedBy;
        return member;
    }

    /** Back as a MEMBER via an invite; {@code joined_at} restarts so the plan shows at the top of their list again. */
    public void rejoin(Instant now) {
        status = MemberStatus.ACTIVE;
        role = PlanRole.MEMBER;
        leftAt = null;
        joinedAt = now;
    }

    public void leave(Instant now) {
        status = MemberStatus.LEFT;
        leftAt = now;
    }

    public void remove(Instant now) {
        status = MemberStatus.REMOVED;
        leftAt = now;
    }

    public void makeOwner() {
        role = PlanRole.OWNER;
    }

    public void makeMember() {
        role = PlanRole.MEMBER;
    }

    public boolean isActive() {
        return status == MemberStatus.ACTIVE;
    }

    public boolean isGuest() {
        return addedBy != null;
    }

    public UUID getAddedBy() {
        return addedBy;
    }

    @PostLoad
    @PostPersist
    void markPersisted() {
        newEntity = false;
    }

    @Override
    public PlanMemberKey getId() {
        return key;
    }

    @Override
    public boolean isNew() {
        return newEntity;
    }

    public UUID getUserId() {
        return key.userId();
    }

    public PlanRole getRole() {
        return role;
    }

    public MemberStatus getStatus() {
        return status;
    }

    public Instant getJoinedAt() {
        return joinedAt;
    }

    public Instant getLeftAt() {
        return leftAt;
    }
}
