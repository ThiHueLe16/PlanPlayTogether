package com.planplaytogether.notification.service;

import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.chat.ChatMessagePostedEvent;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.SettlementChangedEvent;
import com.planplaytogether.notification.domain.PushTargetType;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** Who hears about what. */
class PushEventListenerTest {

    private final UUID plan = UUID.randomUUID();
    private final UUID anna = UUID.randomUUID();
    private final UUID ben = UUID.randomUUID();
    private final UUID maya = UUID.randomUUID();
    private final PushQueue queue = mock(PushQueue.class);
    private final PlanMembershipQuery members = mock(PlanMembershipQuery.class);
    private final UserAccounts users = mock(UserAccounts.class);
    private final PushEventListener listener = new PushEventListener(queue, members, users);

    @BeforeEach
    void setUp() {
        when(queue.active()).thenReturn(true);
        when(members.activeMemberIds(plan)).thenReturn(Set.of(anna, ben, maya));
        when(users.summariesOf(anyCollection())).thenReturn(Map.of(
                anna, new UserSummary(anna, "anna", "Anna", null, false),
                ben, new UserSummary(ben, "ben", null, null, false)));
    }

    @Test
    void aMessageGoesToEveryoneButTheSender() {
        listener.on(new ChatMessagePostedEvent(plan, UUID.randomUUID(), anna, "TEXT", "See you\n at 8!"));

        verify(queue).queue(eq(plan), anyString(), eq(Set.of(ben, maya)), eq("Anna: See you at 8!"),
                eq(PushTargetType.CHAT), eq(null));
    }

    @Test
    void aPhotoWithoutCaptionSaysSoAndANameFallsBackToTheHandle() {
        listener.on(new ChatMessagePostedEvent(plan, UUID.randomUUID(), ben, "IMAGE", null));

        verify(queue).queue(eq(plan), anyString(), eq(Set.of(anna, maya)), eq("@ben sent a photo"),
                eq(PushTargetType.CHAT), eq(null));
    }

    @Test
    void aPaymentToConfirmGoesOnlyToItsCreditor() {
        UUID settlement = UUID.randomUUID();
        listener.on(new SettlementChangedEvent(plan, settlement, ben, ben, anna, Money.of(3200, "EUR"),
                "PENDING_CONFIRMATION"));

        verify(queue).queue(eq(plan), eq("settlement:" + settlement + ":PENDING_CONFIRMATION"), eq(List.of(anna)),
                eq("@ben says they paid you EUR 32.00. Check the proof and confirm."), eq(PushTargetType.SETTLEMENT),
                eq(settlement));
    }

    @Test
    void theOutcomeGoesBackToTheDebtor() {
        UUID settlement = UUID.randomUUID();
        listener.on(new SettlementChangedEvent(plan, settlement, anna, ben, anna, Money.of(300, "JPY"), "REJECTED"));

        verify(queue).queue(eq(plan), anyString(), eq(List.of(ben)), eq("Anna rejected your payment of JPY 300."),
                eq(PushTargetType.SETTLEMENT), eq(settlement));
    }

    @Test
    void aPhotoWithACaptionAndExpenseAndEventTexts() {
        UUID expense = UUID.randomUUID();
        UUID event = UUID.randomUUID();
        listener.on(new ChatMessagePostedEvent(plan, UUID.randomUUID(), anna, "IMAGE", "Sunset"));
        listener.on(new com.planplaytogether.expense.ExpenseLoggedEvent(plan, expense, anna, "Taxi\nride",
                Money.of(2400, "EUR")));
        listener.on(new com.planplaytogether.itinerary.ItineraryEventCreated(plan, event, ben, "Sushi"));

        verify(queue).queue(eq(plan), anyString(), eq(Set.of(ben, maya)), eq("Anna sent a photo: Sunset"),
                eq(PushTargetType.CHAT), eq(null));
        verify(queue).queue(eq(plan), eq("expense-logged:" + expense), eq(Set.of(ben, maya)),
                eq("Anna added “Taxi ride” · EUR 24.00"), eq(PushTargetType.EXPENSE), eq(expense));
        verify(queue).queue(eq(plan), eq("event-created:" + event), eq(Set.of(anna, maya)),
                eq("@ben added “Sushi” to the itinerary"), eq(PushTargetType.EVENT), eq(event));
    }

    @Test
    void confirmedGoesToTheDebtorAndPushesOffBuildNothing() {
        UUID settlement = UUID.randomUUID();
        listener.on(new SettlementChangedEvent(plan, settlement, anna, ben, anna, Money.of(3200, "EUR"), "CONFIRMED"));
        verify(queue).queue(eq(plan), anyString(), eq(List.of(ben)), eq("Anna confirmed your payment of EUR 32.00."),
                eq(PushTargetType.SETTLEMENT), eq(settlement));

        when(queue.active()).thenReturn(false);
        listener.on(new ChatMessagePostedEvent(plan, UUID.randomUUID(), anna, "TEXT", "hi"));
        verify(users, org.mockito.Mockito.times(1)).summariesOf(anyCollection());   // only the first event looked
    }

    @Test
    void nobodyHearsOfTheirOwnActionOrAsAFormerMember() {
        UUID settlement = UUID.randomUUID();
        // The debtor cancels: the creditor hears — unless the creditor left the plan meanwhile.
        when(members.activeMemberIds(plan)).thenReturn(Set.of(ben));
        listener.on(new SettlementChangedEvent(plan, settlement, ben, ben, anna, Money.of(100, "EUR"), "CANCELLED"));

        verify(queue, never()).queue(any(), anyString(), anyCollection(), anyString(), any(), any());
    }
}
