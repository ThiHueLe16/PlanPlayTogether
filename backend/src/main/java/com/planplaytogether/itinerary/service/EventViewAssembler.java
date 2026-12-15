package com.planplaytogether.itinerary.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.itinerary.EventExpenseTotals;
import com.planplaytogether.itinerary.repository.EventAttendeeRepository;
import com.planplaytogether.itinerary.repository.EventDetailRow;
import com.planplaytogether.itinerary.repository.EventPhotoRepository;
import com.planplaytogether.itinerary.repository.EventPhotoRow;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.itinerary.repository.EventSummaryRow;
import com.planplaytogether.itinerary.repository.ItineraryEventRepository;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.ArrayList;
import java.util.Comparator;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.stereotype.Component;

/**
 * Builds event summaries and details with a fixed number of queries, however many events a plan has: the events, then
 * one batch each for attendees, photo counts (detail: photos and their URLs), expense totals and the plan's ACTIVE members (no N+1, CLAUDE.md rule 11).
 */
@Component
public class EventViewAssembler {

    /** Start time, untimed last; then end time, title and id so the order is stable. */
    static final Comparator<EventSummaryView> DAY_ORDER = Comparator
            .comparing(EventSummaryView::startTime, Comparator.nullsLast(Comparator.naturalOrder()))
            .thenComparing(EventSummaryView::endTime, Comparator.nullsLast(Comparator.naturalOrder()))
            .thenComparing(EventSummaryView::title)
            .thenComparing(EventSummaryView::id);

    private final ItineraryEventRepository events;
    private final EventAttendeeRepository attendees;
    private final EventPhotoRepository photos;
    private final PlanMembershipQuery memberships;
    private final UserAccounts users;
    private final ObjectProvider<EventExpenseTotals> expenseTotals;
    private final MediaLibrary media;

    public EventViewAssembler(ItineraryEventRepository events, EventAttendeeRepository attendees,
            EventPhotoRepository photos, PlanMembershipQuery memberships, UserAccounts users,
            ObjectProvider<EventExpenseTotals> expenseTotals, MediaLibrary media) {
        this.events = events;
        this.attendees = attendees;
        this.photos = photos;
        this.memberships = memberships;
        this.users = users;
        this.expenseTotals = expenseTotals;
        this.media = media;
    }

    /** Every non-deleted event of the plan, in {@link #DAY_ORDER}; money in the plan's {@code currency}. */
    public List<EventSummaryView> summariesOf(UUID planId, String currency) {
        List<EventSummaryRow> rows = events.findSummaries(planId);
        if (rows.isEmpty()) {
            return List.of();
        }
        List<UUID> ids = rows.stream().map(EventSummaryRow::id).toList();
        List<UUID> listedIds = rows.stream().filter(row -> !row.everyoneAttends()).map(EventSummaryRow::id).toList();
        Map<UUID, List<UUID>> listed = attendees.findByEvents(listedIds);
        Map<UUID, Long> photoCounts = photos.countByEvents(ids);
        Set<UUID> active = memberships.activeMemberIds(planId);
        Map<UUID, Long> totals = totals(planId, ids);
        return rows.stream()
                .map(row -> summary(row, listed.getOrDefault(row.id(), List.of()), photoCounts, totals, currency, active))
                .sorted(DAY_ORDER)
                .toList();
    }

    public EventDetailView detail(UUID planId, String currency, UUID eventId) {
        EventSummaryRow row = events.findSummary(eventId).orElseThrow(EventService::notFound);
        EventDetailRow detail = events.findDetail(eventId).orElseThrow(EventService::notFound);
        List<UUID> listed = row.everyoneAttends() ? List.of()
                : attendees.findByEvents(List.of(eventId)).getOrDefault(eventId, List.of());
        Set<UUID> active = memberships.activeMemberIds(planId);

        List<EventPhotoRow> photoRows = photos.findByEvent(eventId);
        List<UUID> people = new ArrayList<>(listed);
        people.add(detail.createdBy());
        photoRows.forEach(photo -> people.add(photo.uploadedBy()));
        Map<UUID, UserSummary> summaries = users.summariesOf(people);
        List<UserSummary> attendeeSummaries = listed.stream()
                .filter(summaries::containsKey)
                .map(id -> summaries.get(id).asFormerMember(!active.contains(id)))
                .toList();
        UserSummary creator = summaries.get(detail.createdBy())   // FK to users: always present
                .asFormerMember(!active.contains(detail.createdBy()));

        Map<UUID, MediaUrls> urls = media.urlsOf(photoRows.stream().map(EventPhotoRow::mediaId).toList());
        List<EventPhotoView> photoViews = photoRows.stream()
                .filter(photo -> urls.containsKey(photo.mediaId()))
                .map(photo -> new EventPhotoView(photo.id(), urls.get(photo.mediaId()).url(),
                        urls.get(photo.mediaId()).thumbUrl(),
                        summaries.get(photo.uploadedBy()).asFormerMember(!active.contains(photo.uploadedBy())),
                        photo.createdAt()))
                .toList();

        return new EventDetailView(summary(row, listed, Map.of(eventId, (long) photoRows.size()),
                        totals(planId, List.of(eventId)), currency, active),
                detail.notes(),
                detail.links().stream().map(link -> new EventLinkView(link.label(), link.url())).toList(),
                attendeeSummaries, creator, photoViews);
    }

    private Map<UUID, Long> totals(UUID planId, List<UUID> eventIds) {
        EventExpenseTotals source = expenseTotals.getIfAvailable();
        return source == null ? Map.of() : source.totalsByEvent(planId, eventIds);
    }

    private static EventSummaryView summary(EventSummaryRow row, List<UUID> listed, Map<UUID, Long> photoCounts,
            Map<UUID, Long> totals, String currency, Set<UUID> active) {
        int going = row.everyoneAttends() ? active.size() : (int) listed.stream().filter(active::contains).count();
        return new EventSummaryView(row.id(), row.dayDate(), row.startTime(), row.endTime(), row.title(),
                row.placeName(), row.address(), row.lat(), row.lng(), row.linkCount(),
                photoCounts.getOrDefault(row.id(), 0L),
                totals.containsKey(row.id()) ? Money.of(totals.get(row.id()), currency) : null,
                going, row.everyoneAttends(), row.version());
    }
}
