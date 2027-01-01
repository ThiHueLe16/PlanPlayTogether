package com.planplaytogether.notification.service;

import com.planplaytogether.chat.ChatMessagePostedEvent;
import com.planplaytogether.expense.ExpenseDeletedEvent;
import com.planplaytogether.expense.ExpenseLoggedEvent;
import com.planplaytogether.expense.SettlementChangedEvent;
import com.planplaytogether.itinerary.ItineraryEventCreated;
import com.planplaytogether.itinerary.ItineraryEventDeleted;
import com.planplaytogether.notification.domain.PushTargetType;
import com.planplaytogether.plan.GuestAddedEvent;
import com.planplaytogether.plan.MemberJoinedEvent;
import com.planplaytogether.plan.PlanDeletedEvent;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.modulith.events.ApplicationModuleListener;
import org.springframework.stereotype.Component;

/**
 * Which changes notify whom (contract §12). Never the one who made the change; edits are not notified (too many).
 * Runs after the publishing transaction committed, asynchronously (Spring Modulith tracks each delivery).
 */
@Component
public class PushEventListener {

    private final PushQueue queue;
    private final PlanMembershipQuery members;
    private final UserAccounts users;

    public PushEventListener(PushQueue queue, PlanMembershipQuery members, UserAccounts users) {
        this.queue = queue;
        this.members = members;
        this.users = users;
    }

    @ApplicationModuleListener
    void on(ChatMessagePostedEvent event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.senderId()), event.senderId());
        String body;
        if ("IMAGE".equals(event.type())) {
            body = event.body() == null || event.body().isBlank()
                    ? who + " sent a photo" : who + " sent a photo: " + PushTexts.preview(event.body());
        } else {
            body = who + ": " + PushTexts.preview(event.body() == null ? "" : event.body());
        }
        queue.queue(event.planId(), "chat:" + event.messageId(), othersThan(event.planId(), event.senderId()), body,
                PushTargetType.CHAT, null);
    }

    @ApplicationModuleListener
    void on(ExpenseLoggedEvent event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.actorId()), event.actorId());
        queue.queue(event.planId(), "expense-logged:" + event.expenseId(), othersThan(event.planId(), event.actorId()),
                who + " added “" + PushTexts.preview(event.title()) + "” · " + PushTexts.money(event.amount()),
                PushTargetType.EXPENSE, event.expenseId());
    }

    @ApplicationModuleListener
    void on(ExpenseDeletedEvent event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.actorId()), event.actorId());
        queue.queue(event.planId(), "expense-deleted:" + event.expenseId(), othersThan(event.planId(), event.actorId()),
                who + " deleted “" + PushTexts.preview(event.title()) + "” · " + PushTexts.money(event.amount()),
                PushTargetType.PLAN, null);
    }

    /** Only the other side of the payment hears about it — the one who has to act or learns the outcome. */
    @ApplicationModuleListener
    void on(SettlementChangedEvent event) {
        if (!queue.active()) {
            return;
        }
        Map<UUID, UserSummary> people = people(event.fromUser(), event.toUser());
        String from = PushTexts.name(people, event.fromUser());
        String to = PushTexts.name(people, event.toUser());
        String amount = PushTexts.money(event.amount());
        UUID recipient;
        String body;
        switch (event.status()) {
            case "PENDING_CONFIRMATION" -> {
                recipient = event.toUser();
                body = from + " says they paid you " + amount + ". Check the proof and confirm.";
            }
            case "CONFIRMED" -> {
                recipient = event.fromUser();
                body = to + " confirmed your payment of " + amount + ".";
            }
            case "REJECTED" -> {
                recipient = event.fromUser();
                body = to + " rejected your payment of " + amount + ".";
            }
            case "CANCELLED" -> {
                recipient = event.toUser();
                body = from + " cancelled a payment of " + amount + " to you.";
            }
            default -> {
                return;
            }
        }
        if (recipient.equals(event.actorId()) || !members.activeMemberIds(event.planId()).contains(recipient)) {
            return;
        }
        queue.queue(event.planId(), "settlement:" + event.settlementId() + ":" + event.status(), List.of(recipient),
                body, PushTargetType.SETTLEMENT, event.settlementId());
    }

    @ApplicationModuleListener
    void on(ItineraryEventCreated event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.actorId()), event.actorId());
        queue.queue(event.planId(), "event-created:" + event.eventId(), othersThan(event.planId(), event.actorId()),
                who + " added “" + PushTexts.preview(event.title()) + "” to the itinerary", PushTargetType.EVENT, event.eventId());
    }

    @ApplicationModuleListener
    void on(ItineraryEventDeleted event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.actorId()), event.actorId());
        queue.queue(event.planId(), "event-deleted:" + event.eventId(), othersThan(event.planId(), event.actorId()),
                who + " removed “" + PushTexts.preview(event.title()) + "” from the itinerary", PushTargetType.PLAN, null);
    }

    @ApplicationModuleListener
    void on(MemberJoinedEvent event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.userId()), event.userId());
        queue.queue(event.planId(), "member-joined:" + event.userId() + ":" + event.joinedAt().toEpochMilli(),
                othersThan(event.planId(), event.userId()), who + " joined the plan", PushTargetType.PLAN, null);
    }

    @ApplicationModuleListener
    void on(GuestAddedEvent event) {
        if (!queue.active()) {
            return;
        }
        Map<UUID, UserSummary> people = people(event.actorId(), event.guestId());
        queue.queue(event.planId(), "guest-added:" + event.guestId(), othersThan(event.planId(), event.actorId()),
                PushTexts.name(people, event.actorId()) + " added " + PushTexts.name(people, event.guestId())
                        + " as a guest", PushTargetType.PLAN, null);
    }

    /**
     * Members are still ACTIVE in a deleted plan (it can be restored), so they can be told. Known gap: deleting the
     * same plan again within the dedupe retention (after a restore) is not told a second time.
     */
    @ApplicationModuleListener
    void on(PlanDeletedEvent event) {
        if (!queue.active()) {
            return;
        }
        String who = PushTexts.name(people(event.actorId()), event.actorId());
        queue.queue(event.planId(), "plan-deleted:" + event.planId(), othersThan(event.planId(), event.actorId()),
                who + " deleted the plan", PushTargetType.PLAN, null);
    }

    private Set<UUID> othersThan(UUID planId, UUID actorId) {
        return members.activeMemberIds(planId).stream().filter(id -> !id.equals(actorId))
                .collect(Collectors.toSet());
    }

    private Map<UUID, UserSummary> people(UUID... ids) {
        return users.summariesOf(List.of(ids).stream().distinct().toList());
    }
}
