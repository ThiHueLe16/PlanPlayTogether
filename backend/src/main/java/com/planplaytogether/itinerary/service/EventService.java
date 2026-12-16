package com.planplaytogether.itinerary.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.itinerary.EventExpenseLinks;
import com.planplaytogether.itinerary.EventExpenseOutcome;
import com.planplaytogether.itinerary.ItineraryEventChanged;
import com.planplaytogether.itinerary.ItineraryEventCreated;
import com.planplaytogether.itinerary.ItineraryEventDeleted;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.itinerary.domain.EventContent;
import com.planplaytogether.itinerary.domain.EventSchedule;
import com.planplaytogether.itinerary.domain.ItineraryEvent;
import com.planplaytogether.itinerary.repository.EventAttendeeRepository;
import com.planplaytogether.itinerary.repository.EventPhotoRepository;
import com.planplaytogether.itinerary.repository.ItineraryEventRepository;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import java.time.Clock;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Map;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Events and their attendees (contract §7). Every write first takes the plan's {@code FOR SHARE} lock
 * ({@link PlanAccessGuard#lockForContentChange}: the plan's dates and the caller's membership cannot change
 * underneath) and then the event's row lock, always in that order. {@code version} changes with PATCH only:
 * attendance ("who's going") is changed by many people and must not make a concurrent PATCH conflict.
 */
@Service
public class EventService {

    private final ItineraryEventRepository events;
    private final EventAttendeeRepository attendees;
    private final EventPhotoRepository photos;
    private final PlanAccessGuard access;
    private final PlanMembershipQuery memberships;
    private final EventViewAssembler views;
    private final ObjectProvider<EventExpenseLinks> expenseLinks;
    private final MediaLibrary media;
    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public EventService(ItineraryEventRepository events, EventAttendeeRepository attendees, EventPhotoRepository photos,
            PlanAccessGuard access, PlanMembershipQuery memberships, EventViewAssembler views,
            ObjectProvider<EventExpenseLinks> expenseLinks, MediaLibrary media, ApplicationEventPublisher publisher,
            Clock clock) {
        this.events = events;
        this.attendees = attendees;
        this.photos = photos;
        this.access = access;
        this.memberships = memberships;
        this.views = views;
        this.expenseLinks = expenseLinks;
        this.media = media;
        this.publisher = publisher;
        this.clock = clock;
    }

    @Transactional
    public EventDetailView create(UUID planId, UUID userId, EventInput input) {
        PlanAccess plan = access.lockForContentChange(planId, userId);
        EventSchedule schedule = EventFieldRules.schedule(
                new EventSchedule(input.dayDate(), input.startTime(), input.endTime()), plan);
        EventContent content = EventFieldRules.content(input.title(), input.placeName(), input.address(), input.lat(),
                input.lng(), input.notes(), input.links());
        Set<UUID> going = input.attendeeIds() == null ? null : activeMembersOnly(planId, input.attendeeIds());

        ItineraryEvent event = events.saveAndFlush(
                new ItineraryEvent(planId, schedule, content, going == null, userId, clock.instant()));
        if (going != null) {
            attendees.replace(event.getId(), going);
        }
        publisher.publishEvent(new ItineraryEventCreated(planId, event.getId(), userId, content.title()));
        return views.detail(planId, plan.currency(), event.getId());
    }

    @Transactional(readOnly = true)
    public EventDetailView detail(UUID eventId, UUID userId) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        PlanAccess plan = access.requireActiveMember(planId, userId);
        return views.detail(planId, plan.currency(), eventId);
    }

    /** Any member; {@code version} must match ({@code 409 VERSION_CONFLICT} with {@code details.currentVersion}). */
    @Transactional
    public EventDetailView update(UUID eventId, UUID userId, EventChanges changes) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        PlanAccess plan = access.lockForContentChange(planId, userId);
        ItineraryEvent event = events.findActiveForUpdate(eventId).orElseThrow(EventService::notFound);
        if (event.getVersion() != changes.version()) {
            throw new DomainException(ErrorCode.VERSION_CONFLICT,
                    "Someone else changed this event in the meantime. Reload and try again.",
                    Map.of("currentVersion", event.getVersion()));
        }

        // Validated before anything is written: a refused attendee list must not cost an UPDATE.
        Set<UUID> going = changes.attendeeIds() == null ? null
                : changes.attendeeIds().map(ids -> activeMembersOnly(planId, ids)).orElse(null);

        EventSchedule current = event.schedule();
        EventSchedule schedule = EventFieldRules.schedule(new EventSchedule(
                merge(changes.dayDate(), current.dayDate()),
                merge(changes.startTime(), current.startTime()),
                merge(changes.endTime(), current.endTime())), plan);
        EventContent was = event.content();
        EventContent content = EventFieldRules.content(
                changes.title() == null ? was.title() : changes.title().orElse(null),
                merge(changes.placeName(), was.placeName()),
                merge(changes.address(), was.address()),
                merge(changes.lat(), was.lat()),
                merge(changes.lng(), was.lng()),
                merge(changes.notes(), was.notes()),
                changes.links() == null ? was.links() : changes.links().orElse(List.of()));
        boolean changed = !schedule.equals(current) || !content.equals(was);
        if (changed) {
            event.apply(schedule, content, clock.instant());
            events.flush();   // bumps version now, so the answer carries it
        }
        if (changes.attendeeIds() != null) {
            changed |= setGoing(event, going);
        }
        if (changed) {
            changed(planId, event, userId);
        }
        return views.detail(planId, plan.currency(), eventId);
    }

    /** {@code everyone == true} → everyone is going; else exactly {@code userIds} (may be empty = nobody). */
    @Transactional
    public EventDetailView setAttendees(UUID eventId, UUID userId, boolean everyone, List<UUID> userIds) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        PlanAccess plan = access.lockForContentChange(planId, userId);
        ItineraryEvent event = events.findActiveForUpdate(eventId).orElseThrow(EventService::notFound);
        if (setGoing(event, everyone ? null : activeMembersOnly(planId, userIds))) {
            changed(planId, event, userId);
        }
        return views.detail(planId, plan.currency(), eventId);
    }

    /** "I'm going": nothing to do while everyone is going. */
    @Transactional
    public void going(UUID eventId, UUID userId) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        access.lockForContentChange(planId, userId);
        ItineraryEvent event = events.findActiveForUpdate(eventId).orElseThrow(EventService::notFound);
        if (!event.isEveryoneAttends() && attendees.add(eventId, userId)) {
            changed(planId, event, userId);
        }
    }

    /** "Not going": while everyone is going, the list becomes every other ACTIVE member. */
    @Transactional
    public void notGoing(UUID eventId, UUID userId) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        access.lockForContentChange(planId, userId);
        ItineraryEvent event = events.findActiveForUpdate(eventId).orElseThrow(EventService::notFound);
        if (event.isEveryoneAttends()) {
            Set<UUID> others = new LinkedHashSet<>(memberships.activeMemberIds(planId));
            others.remove(userId);
            setGoing(event, others);
            changed(planId, event, userId);
        } else if (attendees.remove(eventId, userId)) {
            changed(planId, event, userId);
        }
    }

    /**
     * The event's creator or the plan OWNER. Soft delete; its photos are removed; its expenses move to plan level, or
     * with {@code deleteExpenses} those the caller may delete are deleted (expense module, {@link EventExpenseLinks}).
     */
    @Transactional
    public EventDeletionView delete(UUID eventId, UUID userId, boolean deleteExpenses) {
        UUID planId = events.findPlanId(eventId).orElseThrow(EventService::notFound);
        PlanAccess plan = access.lockForContentChange(planId, userId);
        ItineraryEvent event = events.findActiveForUpdate(eventId).orElseThrow(EventService::notFound);
        if (!event.getCreatedBy().equals(userId) && !plan.isOwner()) {
            throw new DomainException(ErrorCode.FORBIDDEN, "Only the event's creator or the plan owner can delete it.");
        }

        EventExpenseLinks links = expenseLinks.getIfAvailable();
        EventExpenseOutcome expenses = links == null ? EventExpenseOutcome.NONE
                : links.releaseExpenses(planId, eventId, userId, deleteExpenses);
        List<UUID> photoMediaIds = photos.deleteForEvent(eventId);
        media.release(photoMediaIds);
        event.softDelete(clock.instant());
        publisher.publishEvent(new ItineraryEventDeleted(planId, eventId, userId, event.content().title(),
                expenses.moved(), expenses.deleted()));
        return new EventDeletionView(expenses.moved(), expenses.deleted(), photoMediaIds.size());
    }

    private void changed(UUID planId, ItineraryEvent event, UUID actorId) {
        publisher.publishEvent(new ItineraryEventChanged(planId, event.getId(), actorId));
    }

    /**
     * {@code going == null}: everyone; else exactly these people. Never bumps {@code version} (see the entity).
     *
     * @return whether anything changed (sending the current list writes nothing)
     */
    private boolean setGoing(ItineraryEvent event, Set<UUID> going) {
        boolean same = going == null ? event.isEveryoneAttends()
                : !event.isEveryoneAttends() && going.equals(Set.copyOf(attendees.findByEvents(List.of(event.getId()))
                        .getOrDefault(event.getId(), List.of())));
        if (same) {
            return false;
        }
        event.setEveryoneAttends(going == null, clock.instant());
        attendees.replace(event.getId(), going == null ? Set.of() : going);
        return true;
    }

    /** {@code 422 PARTICIPANT_NOT_MEMBER} with {@code details.userIds} for anyone not ACTIVE in the plan. */
    private Set<UUID> activeMembersOnly(UUID planId, List<UUID> userIds) {
        Set<UUID> requested = new LinkedHashSet<>(userIds);
        Set<UUID> active = memberships.activeMemberIds(planId);
        List<UUID> outsiders = new ArrayList<>(requested);
        outsiders.removeAll(active);
        if (!outsiders.isEmpty()) {
            throw new DomainException(ErrorCode.PARTICIPANT_NOT_MEMBER, "Only current members of the plan can go.",
                    Map.of("userIds", outsiders));
        }
        return requested;
    }

    private static <T> T merge(Optional<T> change, T current) {
        return change == null ? current : change.orElse(null);
    }

    static DomainException notFound() {
        return new DomainException(ErrorCode.EVENT_NOT_FOUND, "This event does not exist.");
    }
}
