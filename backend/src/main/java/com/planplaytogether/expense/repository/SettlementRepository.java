package com.planplaytogether.expense.repository;

import com.planplaytogether.expense.domain.Settlement;
import com.planplaytogether.expense.domain.SettlementStatus;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;

/** Settlements; lists are keyset pages, newest first. */
public interface SettlementRepository extends JpaRepository<Settlement, UUID> {

    String ROW = """
            select new com.planplaytogether.expense.repository.SettlementRow(s.id, s.fromUser, s.toUser,
                s.amountMinor, s.currency, s.proofMediaId, s.note, s.status, s.rejectReason, s.createdAt, s.decidedAt,
                s.version)
            from Settlement s
            """;

    /** The plan of a settlement, without loading it (it is locked and loaded after the plan). */
    @Query("select s.planId from Settlement s where s.id = :id")
    Optional<UUID> findPlanId(UUID id);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select s from Settlement s where s.id = :id")
    Optional<Settlement> findForUpdate(UUID id);

    @Query(ROW + "where s.id = :id")
    Optional<SettlementRow> findRow(UUID id);

    /** First page, newest first; {@code status} null = every status. */
    @Query(ROW + """
            where s.planId = :planId and (:status is null or s.status = :status)
            order by s.createdAt desc, s.id desc""")
    List<SettlementRow> findFirstPage(UUID planId, SettlementStatus status, Limit limit);

    @Query(ROW + """
            where s.planId = :planId and (:status is null or s.status = :status)
              and (s.createdAt < :afterAt or (s.createdAt = :afterAt and s.id < :afterId))
            order by s.createdAt desc, s.id desc""")
    List<SettlementRow> findPageAfter(UUID planId, SettlementStatus status, Instant afterAt, UUID afterId,
            Limit limit);

    /** Every PENDING settlement the member is a party of. */
    @Query(ROW + """
            where s.planId = :planId and s.status = com.planplaytogether.expense.domain.SettlementStatus.PENDING_CONFIRMATION
              and (s.fromUser = :userId or s.toUser = :userId)""")
    List<SettlementRow> findPendingOf(UUID planId, UUID userId);

    /** A PENDING settlement between the two, in either direction (the schema allows at most one). */
    @Query("""
            select s.id from Settlement s
            where s.planId = :planId and s.status = com.planplaytogether.expense.domain.SettlementStatus.PENDING_CONFIRMATION
              and ((s.fromUser = :a and s.toUser = :b) or (s.fromUser = :b and s.toUser = :a))""")
    Optional<UUID> findPendingBetween(UUID planId, UUID a, UUID b);
}
