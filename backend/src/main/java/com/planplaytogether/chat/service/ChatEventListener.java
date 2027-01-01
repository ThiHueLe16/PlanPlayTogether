package com.planplaytogether.chat.service;

import com.planplaytogether.chat.domain.ActivityType;
import com.planplaytogether.chat.domain.ChatRefType;
import com.planplaytogether.chat.domain.PlanSection;
import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.ExpenseDeletedEvent;
import com.planplaytogether.expense.ExpenseEditedEvent;
import com.planplaytogether.expense.ExpenseLoggedEvent;
import com.planplaytogether.expense.SettlementChangedEvent;
import com.planplaytogether.itinerary.ItineraryEventChanged;
import com.planplaytogether.itinerary.ItineraryEventCreated;
import com.planplaytogether.itinerary.ItineraryEventDeleted;
import com.planplaytogether.plan.GuestAddedEvent;
import com.planplaytogether.plan.GuestRenamedEvent;
import com.planplaytogether.plan.MemberJoinedEvent;
import com.planplaytogether.plan.MembershipEndedEvent;
import com.planplaytogether.plan.PlanDeletedEvent;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.math.BigDecimal;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.modulith.events.ApplicationModuleListener;
import org.springframework.stereotype.Component;

/**
 * Other modules' domain events → SYSTEM chat messages, activity records for the section badges
 * ({@link PlanActivityRecorder}) and activity signals (subscription drops:
 * {@link PlanSubscriptionDropper}). Runs after the
 * publishing transaction committed, asynchronously, in a transaction of its own (Spring Modulith tracks each
 * delivery in {@code event_publication}). Texts are English snapshots with a {@code ref} for tap-through.
 */
@Component
public class ChatEventListener {

    private final SystemMessageWriter system;
    private final ChatBroadcaster broadcaster;
    private final UserAccounts users;
    private final PlanActivityRecorder activity;

    public ChatEventListener(SystemMessageWriter system, ChatBroadcaster broadcaster, UserAccounts users,
            PlanActivityRecorder activity) {
        this.system = system;
        this.broadcaster = broadcaster;
        this.users = users;
        this.activity = activity;
    }

    @ApplicationModuleListener
    void on(ExpenseLoggedEvent event) {
        Map<UUID, UserSummary> people = people(event.actorId());
        system.write(event.planId(), "expense-logged:" + event.expenseId(),
                name(people, event.actorId()) + " added “" + event.title() + "” · " + format(event.amount()),
                ChatRefType.EXPENSE, event.expenseId());
        activity.record(event.planId(), PlanSection.EXPENSES, event.expenseId(), event.actorId());
        signal(event.planId(), ActivityType.EXPENSE_CHANGED, event.expenseId(), people.get(event.actorId()));
        signal(event.planId(), ActivityType.BALANCES_CHANGED, null, people.get(event.actorId()));
    }

    @ApplicationModuleListener
    void on(ExpenseEditedEvent event) {
        activity.record(event.planId(), PlanSection.EXPENSES, event.expenseId(), event.actorId());
        UserSummary actor = people(event.actorId()).get(event.actorId());
        signal(event.planId(), ActivityType.EXPENSE_CHANGED, event.expenseId(), actor);
        if (event.balancesChanged()) {
            signal(event.planId(), ActivityType.BALANCES_CHANGED, null, actor);
        }
    }

    @ApplicationModuleListener
    void on(ExpenseDeletedEvent event) {
        Map<UUID, UserSummary> people = people(event.actorId());
        system.write(event.planId(), "expense-deleted:" + event.expenseId(),
                name(people, event.actorId()) + " deleted “" + event.title() + "” · " + format(event.amount()),
                ChatRefType.EXPENSE, event.expenseId());
        activity.record(event.planId(), PlanSection.EXPENSES, event.expenseId(), event.actorId());
        signal(event.planId(), ActivityType.EXPENSE_CHANGED, event.expenseId(), people.get(event.actorId()));
        signal(event.planId(), ActivityType.BALANCES_CHANGED, null, people.get(event.actorId()));
    }

    @ApplicationModuleListener
    void on(SettlementChangedEvent event) {
        Map<UUID, UserSummary> people = people(event.actorId(), event.fromUser(), event.toUser());
        String from = name(people, event.fromUser());
        String to = name(people, event.toUser());
        String amount = format(event.amount());
        String body = switch (event.status()) {
            case "PENDING_CONFIRMATION" -> from + " paid " + to + " " + amount + " · waiting for confirmation";
            case "CONFIRMED" -> to + " confirmed " + from + "’s payment of " + amount;
            case "REJECTED" -> to + " rejected " + from + "’s payment of " + amount;
            case "CANCELLED" -> from + " cancelled a payment of " + amount + " to " + to;
            default -> null;
        };
        if (body != null) {
            system.write(event.planId(), "settlement:" + event.settlementId() + ":" + event.status(), body,
                    ChatRefType.SETTLEMENT, event.settlementId());
        }
        activity.record(event.planId(), PlanSection.EXPENSES, event.settlementId(), event.actorId());
        UserSummary actor = people.get(event.actorId());
        signal(event.planId(), ActivityType.SETTLEMENT_CHANGED, event.settlementId(), actor);
        if ("CONFIRMED".equals(event.status())) {
            signal(event.planId(), ActivityType.BALANCES_CHANGED, null, actor);
        }
    }

    @ApplicationModuleListener
    void on(ItineraryEventCreated event) {
        Map<UUID, UserSummary> people = people(event.actorId());
        system.write(event.planId(), "event-created:" + event.eventId(),
                name(people, event.actorId()) + " added “" + event.title() + "” to the itinerary", ChatRefType.EVENT,
                event.eventId());
        activity.record(event.planId(), PlanSection.ITINERARY, event.eventId(), event.actorId());
        signal(event.planId(), ActivityType.EVENT_CHANGED, event.eventId(), people.get(event.actorId()));
    }

    @ApplicationModuleListener
    void on(ItineraryEventChanged event) {
        activity.record(event.planId(), PlanSection.ITINERARY, event.eventId(), event.actorId());
        signal(event.planId(), ActivityType.EVENT_CHANGED, event.eventId(),
                people(event.actorId()).get(event.actorId()));
    }

    @ApplicationModuleListener
    void on(ItineraryEventDeleted event) {
        Map<UUID, UserSummary> people = people(event.actorId());
        String body = name(people, event.actorId()) + " removed “" + event.title() + "” from the itinerary";
        int deleted = event.deletedExpenses();
        if (deleted > 0 && event.movedExpenses() == 0) {
            body += deleted == 1 ? " with its expense" : " with its " + deleted + " expenses";
        } else if (deleted > 0) {   // the others (not the actor's to delete) moved to plan level
            body += ", deleting " + deleted + " of its expenses";
        }
        system.write(event.planId(), "event-deleted:" + event.eventId(), body, ChatRefType.EVENT, event.eventId());
        activity.record(event.planId(), PlanSection.ITINERARY, event.eventId(), event.actorId());
        if (event.movedExpenses() + event.deletedExpenses() > 0) {   // its expenses, as one change
            activity.record(event.planId(), PlanSection.EXPENSES, event.eventId(), event.actorId());
        }
        UserSummary actor = people.get(event.actorId());
        signal(event.planId(), ActivityType.EVENT_CHANGED, event.eventId(), actor);
        // One signal for all of the event's expenses (moved to plan level or deleted), not one per expense.
        if (event.movedExpenses() + event.deletedExpenses() > 0) {
            signal(event.planId(), ActivityType.EXPENSE_CHANGED, null, actor);
        }
        if (event.deletedExpenses() > 0) {
            signal(event.planId(), ActivityType.BALANCES_CHANGED, null, actor);
        }
    }

    @ApplicationModuleListener
    void on(MemberJoinedEvent event) {
        Map<UUID, UserSummary> people = people(event.userId());
        system.write(event.planId(), "member-joined:" + event.userId() + ":" + event.joinedAt().toEpochMilli(),
                name(people, event.userId()) + " joined the plan", ChatRefType.MEMBER, event.userId());
        signal(event.planId(), ActivityType.MEMBER_CHANGED, event.userId(), people.get(event.userId()));
    }

    @ApplicationModuleListener
    void on(GuestAddedEvent event) {
        Map<UUID, UserSummary> people = people(event.guestId(), event.actorId());
        system.write(event.planId(), "guest-added:" + event.guestId(),
                name(people, event.actorId()) + " added " + name(people, event.guestId()) + " as a guest",
                // refId = whoever added them: the unread count skips MEMBER lines about the reader themselves.
                ChatRefType.MEMBER, event.actorId());
        signal(event.planId(), ActivityType.MEMBER_CHANGED, event.guestId(), people.get(event.actorId()));
    }

    /** No chat line: only the members' screens refresh the name. */
    @ApplicationModuleListener
    void on(GuestRenamedEvent event) {
        signal(event.planId(), ActivityType.MEMBER_CHANGED, event.guestId(), people(event.actorId()).get(event.actorId()));
    }

    @ApplicationModuleListener
    void on(MembershipEndedEvent event) {
        Map<UUID, UserSummary> people = people(event.userId(), event.actorId());
        String who = name(people, event.userId());
        system.write(event.planId(), "member-ended:" + event.userId() + ":" + event.at().toEpochMilli(),
                event.removed() ? who + " was removed from the plan" : who + " left the plan", ChatRefType.MEMBER,
                event.userId());
        signal(event.planId(), ActivityType.MEMBER_CHANGED, event.userId(), people.get(event.actorId()));
    }

    @ApplicationModuleListener
    void on(PlanDeletedEvent event) {
        // Subscriptions were already dropped (PlanSubscriptionDropper); members learn it from /user/queue/errors.
        signal(event.planId(), ActivityType.PLAN_DELETED, event.planId(), people(event.actorId()).get(event.actorId()));
    }

    private void signal(UUID planId, ActivityType type, UUID entityId, UserSummary actor) {
        broadcaster.activity(planId, new ActivitySignal(type.name(), entityId, actor));
    }

    private Map<UUID, UserSummary> people(UUID... ids) {
        return users.summariesOf(List.of(ids).stream().distinct().toList());
    }

    private static String name(Map<UUID, UserSummary> people, UUID userId) {
        UserSummary person = people.get(userId);
        return person == null || person.displayName() == null ? "Someone" : person.displayName();
    }

    /** {@code EUR 18.55}, {@code JPY 3000}: exact, from minor units and the currency's exponent. */
    static String format(Money money) {
        int exponent = CurrencyMinorUnits.exponentOf(money.currency());
        return money.currency() + " " + BigDecimal.valueOf(money.amountMinor(), exponent).toPlainString();
    }
}
