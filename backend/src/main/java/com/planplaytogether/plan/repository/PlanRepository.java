package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.domain.Plan;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * Plans. "My plans" is a keyset page over {@code plan_members_user_active_idx (user_id, joined_at DESC, plan_id)}:
 * order {@code joined_at DESC, plan_id ASC} exactly as the index, so no sort step is needed.
 */
public interface PlanRepository extends JpaRepository<Plan, UUID> {

    /** Row-locks the plan to serialize membership changes (accept, leave, remove, transfer) and edits on it. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select p from Plan p where p.id = :id")
    Optional<Plan> findByIdForUpdate(UUID id);

    @Query("""
            select new com.planplaytogether.plan.repository.PlanAccessRow(
                p.id, p.currency, p.startDate, p.endDate, p.deletedAt, m.role, m.status)
            from Plan p left join PlanMember m on m.key.planId = p.id and m.key.userId = :userId
            where p.id = :planId""")
    Optional<PlanAccessRow> findAccess(UUID planId, UUID userId);

    /**
     * Sets the cover of a plan created in this transaction, without bumping {@code version}: a new plan starts at
     * version 0 whether or not it has a cover. Edits go through the entity ({@code Plan.changeCover}). Clears the
     * persistence context, so a stale {@code Plan} (cover still null) can never be written back.
     *
     * @return the number of rows updated: 1, or 0 when the plan was already edited
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query(value = "UPDATE plans SET cover_media_id = :coverMediaId WHERE id = :planId AND version = 0",
            nativeQuery = true)
    int setInitialCover(UUID planId, UUID coverMediaId);

    /** {@code FOR SHARE}: content writes in other modules wait for plan edits, membership changes and deletion. */
    @Query(value = "SELECT id FROM plans WHERE id = :id FOR SHARE", nativeQuery = true)
    Optional<UUID> lockShared(UUID id);

    @Query("""
            select new com.planplaytogether.plan.repository.PlanDetailRow(
                p.id, p.title, p.description, p.destination, p.startDate, p.endDate, p.currency, p.coverMediaId,
                p.createdBy, p.version)
            from Plan p where p.id = :planId and p.deletedAt is null""")
    Optional<PlanDetailRow> findDetail(UUID planId);

    /** Plans the user deleted that are still restorable, newest deletion first ({@code plans_deleted_by_idx}). */
    @Query("""
            select new com.planplaytogether.plan.repository.DeletedPlanRow(p.id, p.title, p.deletedAt, p.purgeAfter)
            from Plan p
            where p.deletedBy = :userId and p.deletedAt is not null and p.purgeAfter > :now
            order by p.deletedAt desc""")
    List<DeletedPlanRow> findRestorableDeletedBy(UUID userId, Instant now, Limit limit);

    @Query("""
            select new com.planplaytogether.plan.repository.PlanCardRow(
                p.id, p.title, p.destination, p.startDate, p.endDate, p.currency, p.coverMediaId, m.joinedAt)
            from PlanMember m join Plan p on p.id = m.key.planId
            where m.key.userId = :userId and m.status = com.planplaytogether.plan.domain.MemberStatus.ACTIVE
              and p.deletedAt is null
            order by m.joinedAt desc, m.key.planId asc""")
    List<PlanCardRow> findMyPlansFirstPage(UUID userId, Limit limit);

    @Query("""
            select new com.planplaytogether.plan.repository.PlanCardRow(
                p.id, p.title, p.destination, p.startDate, p.endDate, p.currency, p.coverMediaId, m.joinedAt)
            from PlanMember m join Plan p on p.id = m.key.planId
            where m.key.userId = :userId and m.status = com.planplaytogether.plan.domain.MemberStatus.ACTIVE
              and p.deletedAt is null
              and (m.joinedAt < :afterJoinedAt or (m.joinedAt = :afterJoinedAt and m.key.planId > :afterPlanId))
            order by m.joinedAt desc, m.key.planId asc""")
    List<PlanCardRow> findMyPlansAfter(UUID userId, Instant afterJoinedAt, UUID afterPlanId, Limit limit);
}
