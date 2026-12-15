package com.planplaytogether.itinerary.repository;

import com.planplaytogether.itinerary.domain.ItineraryEvent;
import jakarta.persistence.LockModeType;
import java.time.LocalDate;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Query;

/** Itinerary events. Plan-wide reads use {@code itinerary_events_plan_day_idx} (partial, non-deleted). */
public interface ItineraryEventRepository extends JpaRepository<ItineraryEvent, UUID> {

    @Query("select e from ItineraryEvent e where e.id = :id and e.deletedAt is null")
    Optional<ItineraryEvent> findActive(UUID id);

    /** Row-locks the event so attendee changes on it run one after the other. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select e from ItineraryEvent e where e.id = :id and e.deletedAt is null")
    Optional<ItineraryEvent> findActiveForUpdate(UUID id);

    @Query("""
            select new com.planplaytogether.itinerary.repository.EventSummaryRow(
                e.id, e.dayDate, e.startTime, e.endTime, e.title, e.placeName, e.address, e.lat, e.lng,
                cast(function('jsonb_array_length', e.links) as integer), e.everyoneAttends, e.version)
            from ItineraryEvent e
            where e.planId = :planId and e.deletedAt is null""")
    List<EventSummaryRow> findSummaries(UUID planId);

    @Query("""
            select new com.planplaytogether.itinerary.repository.EventSummaryRow(
                e.id, e.dayDate, e.startTime, e.endTime, e.title, e.placeName, e.address, e.lat, e.lng,
                cast(function('jsonb_array_length', e.links) as integer), e.everyoneAttends, e.version)
            from ItineraryEvent e
            where e.id = :id and e.deletedAt is null""")
    Optional<EventSummaryRow> findSummary(UUID id);

    @Query("""
            select new com.planplaytogether.itinerary.repository.EventDetailRow(e.notes, e.links, e.createdBy)
            from ItineraryEvent e where e.id = :id and e.deletedAt is null""")
    Optional<EventDetailRow> findDetail(UUID id);

    /** The plan of a non-deleted event, without loading it (the event is locked and loaded only after the plan). */
    @Query("select e.planId from ItineraryEvent e where e.id = :id and e.deletedAt is null")
    Optional<UUID> findPlanId(UUID id);

    @Query("""
            select e.id from ItineraryEvent e
            where e.planId = :planId and e.deletedAt is null and (e.dayDate < :startDate or e.dayDate > :endDate)
            order by e.dayDate, e.id""")
    List<UUID> findIdsOutside(UUID planId, LocalDate startDate, LocalDate endDate);

    /** {@code FOR SHARE}: event deletion ({@code FOR UPDATE}) waits for whoever links an expense to the event. */
    /** Locks the non-deleted event row {@code FOR SHARE}; returns its id, empty if there is none in this plan. */
    @Query(value = "SELECT id FROM itinerary_events WHERE id = :id AND plan_id = :planId AND deleted_at IS NULL FOR SHARE",
            nativeQuery = true)
    Optional<UUID> lockActiveShared(UUID id, UUID planId);

    @Query("""
            select new com.planplaytogether.itinerary.repository.EventTitleRow(e.id, e.title)
            from ItineraryEvent e where e.id in :ids and e.deletedAt is null""")
    List<EventTitleRow> findTitles(Collection<UUID> ids);

    @Query("select count(e) from ItineraryEvent e where e.planId = :planId and e.deletedAt is null")
    long countActive(UUID planId);
}
