package com.planplaytogether.expense.repository;

import com.planplaytogether.expense.domain.Expense;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;

/**
 * Expenses. The list is a keyset page over {@code expenses_plan_keyset_idx (plan_id, created_at DESC, id DESC)}, newest
 * first, optionally for one event.
 */
public interface ExpenseRepository extends JpaRepository<Expense, UUID> {

    String ROW = """
            select new com.planplaytogether.expense.repository.ExpenseRow(
                e.id, e.title, e.paidBy, e.amountMinor, e.currency, e.originalAmountMinor, e.originalCurrency, e.fxRate,
                e.fxRateSource, e.fxRateAsOf, e.splitType, e.eventId, e.receiptMediaId, e.createdBy, e.createdAt,
                e.version)
            from Expense e
            """;

    /** The plan of a non-deleted expense, without loading it (it is locked and loaded after the plan). */
    @Query("select e.planId from Expense e where e.id = :id and e.deletedAt is null")
    Optional<UUID> findPlanId(UUID id);

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select e from Expense e where e.id = :id and e.deletedAt is null")
    Optional<Expense> findActiveForUpdate(UUID id);

    @Query(ROW + "where e.id = :id and e.deletedAt is null")
    Optional<ExpenseRow> findRow(UUID id);

    @Query(ROW + """
            where e.planId = :planId and e.deletedAt is null and (:eventId is null or e.eventId = :eventId)
            order by e.createdAt desc, e.id desc""")
    List<ExpenseRow> findFirstPage(UUID planId, UUID eventId, Limit limit);

    @Query(ROW + """
            where e.planId = :planId and e.deletedAt is null and (:eventId is null or e.eventId = :eventId)
              and (e.createdAt < :afterAt or (e.createdAt = :afterAt and e.id < :afterId))
            order by e.createdAt desc, e.id desc""")
    List<ExpenseRow> findPageAfter(UUID planId, UUID eventId, Instant afterAt, UUID afterId, Limit limit);

    /** Sum of non-deleted expenses per event (plan-currency minor units); events without expenses are absent. */
    @Query("""
            select new com.planplaytogether.expense.repository.EventTotalRow(e.eventId, sum(e.amountMinor))
            from Expense e where e.planId = :planId and e.eventId in :eventIds and e.deletedAt is null
            group by e.eventId""")
    List<EventTotalRow> totalsByEvent(UUID planId, Collection<UUID> eventIds);

    @Query("select count(e) from Expense e where e.planId = :planId and e.deletedAt is null")
    long countActive(UUID planId);

    /** Non-deleted expenses of the plan with the person as payer or participant. */
    @Query(value = """
            SELECT count(*) FROM expenses e
            WHERE e.plan_id = :planId AND e.deleted_at IS NULL
              AND (e.paid_by = :userId
                   OR EXISTS (SELECT 1 FROM expense_splits s WHERE s.expense_id = e.id AND s.user_id = :userId))""",
            nativeQuery = true)
    long countInvolving(UUID planId, UUID userId);

    /** Locks the event's non-deleted expenses (the event itself is locked by the caller). */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select e from Expense e where e.planId = :planId and e.eventId = :eventId and e.deletedAt is null")
    List<Expense> findActiveOfEventForUpdate(UUID planId, UUID eventId);
}
