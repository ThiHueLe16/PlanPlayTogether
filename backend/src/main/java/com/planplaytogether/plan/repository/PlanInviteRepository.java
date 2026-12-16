package com.planplaytogether.plan.repository;

import com.planplaytogether.plan.domain.PlanInvite;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/** Plan invites, found by token hash or join code (both unique-indexed). */
public interface PlanInviteRepository extends JpaRepository<PlanInvite, UUID> {

    Optional<PlanInvite> findByTokenHash(String tokenHash);

    Optional<PlanInvite> findByJoinCode(String joinCode);

    boolean existsByJoinCode(String joinCode);

    boolean existsByIdAndRevokedAtIsNotNull(UUID id);

    /** Usable invites of a plan: not revoked, not expired, uses left. */
    @Query("""
            select new com.planplaytogether.plan.repository.InviteRow(i.id, i.joinCode, i.expiresAt, i.useCount, i.maxUses)
            from PlanInvite i
            where i.planId = :planId and i.revokedAt is null and i.expiresAt > :now
              and (i.maxUses is null or i.useCount < i.maxUses)
            order by i.createdAt desc""")
    List<InviteRow> findUsable(UUID planId, Instant now);

    /** Takes one use if the invite is still usable; @return 1 if taken, 0 if revoked/expired/used up. */
    @Modifying
    @Query("""
            update PlanInvite i set i.useCount = i.useCount + 1
            where i.id = :id and i.revokedAt is null and i.expiresAt > :now
              and (i.maxUses is null or i.useCount < i.maxUses)""")
    int takeUse(UUID id, Instant now);
}
