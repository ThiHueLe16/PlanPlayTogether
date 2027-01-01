package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.domain.MemberStatus;
import com.planplaytogether.plan.domain.PlanMember;
import com.planplaytogether.plan.domain.PlanMemberKey;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;

/** Memberships. Rows are never deleted (except by the plan purge cascade). */
public interface PlanMemberRepository extends JpaRepository<PlanMember, PlanMemberKey> {

    /** First four ACTIVE members per plan (by joined_at, user_id) plus each plan's ACTIVE count, in one query. */
    @Query(value = """
            SELECT plan_id AS planId, user_id AS userId, member_count AS memberCount
            FROM (SELECT plan_id, user_id,
                         row_number() OVER (PARTITION BY plan_id ORDER BY joined_at, user_id) AS rn,
                         count(*) OVER (PARTITION BY plan_id) AS member_count
                  FROM plan_members
                  WHERE plan_id IN (:planIds) AND status = 'ACTIVE') ranked
            WHERE rn <= 4
            ORDER BY plan_id, rn""", nativeQuery = true)
    List<MemberPreviewRow> findMemberPreviews(Collection<UUID> planIds);

    @Query("""
            select new com.planplaytogether.plan.repository.MemberRow(
                m.key.userId, m.role, m.status, m.joinedAt, m.leftAt, m.addedBy)
            from PlanMember m where m.key.planId = :planId and m.status in :statuses
            order by m.joinedAt, m.key.userId""")
    List<MemberRow> findMembers(UUID planId, Collection<MemberStatus> statuses);

    @Query("""
            select new com.planplaytogether.plan.repository.MembershipStateRow(m.status, m.leftAt)
            from PlanMember m where m.key.planId = :planId and m.key.userId = :userId""")
    Optional<MembershipStateRow> findState(UUID planId, UUID userId);

    @Query("""
            select m from PlanMember m
            where m.key.planId = :planId and m.role = com.planplaytogether.plan.PlanRole.OWNER
              and m.status = com.planplaytogether.plan.domain.MemberStatus.ACTIVE""")
    Optional<PlanMember> findActiveOwner(UUID planId);

    /** The member's (latest) join time while ACTIVE: nothing from before it is unread. */
    @Query("""
            select m.joinedAt from PlanMember m
            where m.key.planId = :planId and m.key.userId = :userId
              and m.status = com.planplaytogether.plan.domain.MemberStatus.ACTIVE""")
    Optional<Instant> findActiveJoinedAt(UUID planId, UUID userId);

    @Query("""
            select count(m) > 0 from PlanMember m
            where m.key.planId = :planId and m.key.userId = :userId and m.addedBy is not null""")
    boolean isGuest(UUID planId, UUID userId);

    @Query("select m.key.userId from PlanMember m where m.key.planId = :planId and m.status in :statuses")
    Set<UUID> findUserIds(UUID planId, Collection<MemberStatus> statuses);

    @Query("""
            select count(m) from PlanMember m
            where m.key.planId = :planId and m.status = com.planplaytogether.plan.domain.MemberStatus.ACTIVE""")
    long countActive(UUID planId);

    /** ACTIVE members who have an account (guests left out): who could still own or use the plan. */
    @Query("""
            select count(m) from PlanMember m
            where m.key.planId = :planId and m.status = com.planplaytogether.plan.domain.MemberStatus.ACTIVE
              and m.addedBy is null""")
    long countActiveWithAccount(UUID planId);

    /**
     * Both are ACTIVE members of at least one plan that is not deleted; stops at the first match
     * ({@code plan_members_user_active_idx} for the viewer, then primary-key lookups).
     */
    @Query(value = """
            SELECT EXISTS (
                SELECT 1 FROM plan_members a
                JOIN plan_members b ON b.plan_id = a.plan_id AND b.user_id = :otherId AND b.status = 'ACTIVE'
                JOIN plans p ON p.id = a.plan_id AND p.deleted_at IS NULL
                WHERE a.user_id = :viewerId AND a.status = 'ACTIVE')""", nativeQuery = true)
    boolean shareActivePlan(UUID viewerId, UUID otherId);
}
