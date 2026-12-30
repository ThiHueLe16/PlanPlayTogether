package com.planplaytogether.notification.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushEnvironment;
import com.planplaytogether.notification.domain.PushTargetType;
import com.planplaytogether.notification.repository.PlanPushMuteRepository;
import com.planplaytogether.notification.repository.PushDedupeRepository;
import com.planplaytogether.notification.repository.PushDeviceRepository;
import com.planplaytogether.notification.repository.PushOutboxRepository;
import com.planplaytogether.plan.PlanTitles;
import java.time.Clock;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

class PushQueueTest {

    private final UUID plan = UUID.randomUUID();
    private final UUID ben = UUID.randomUUID();
    private final UUID maya = UUID.randomUUID();
    private final PushOutboxRepository outbox = mock(PushOutboxRepository.class);
    private final PushDedupeRepository dedupe = mock(PushDedupeRepository.class);
    private final PushDeviceRepository devices = mock(PushDeviceRepository.class);
    private final PlanPushMuteRepository mutes = mock(PlanPushMuteRepository.class);
    private final PlanTitles titles = mock(PlanTitles.class);
    private final PushSender sender = mock(PushSender.class);
    private final PushQueue queue = new PushQueue(outbox, dedupe, devices, mutes, titles, sender, Clock.systemUTC());

    @BeforeEach
    void setUp() {
        when(sender.enabled()).thenReturn(true);
        when(titles.titlesOf(List.of(plan))).thenReturn(Map.of(plan, "Lisbon"));
        when(devices.devicesOf(anyCollection())).thenReturn(Map.of(
                ben, List.of(device("aa"), device("bb")),
                maya, List.of(device("cc"))));
        when(dedupe.firstTime(any(), any())).thenReturn(true);
    }

    private static PushDevice device(String hex) {
        return new PushDevice(hex.repeat(32), PushEnvironment.SANDBOX);
    }

    @Test
    void oneRowPerRecipientDeviceUnderOneNotificationId() {
        queue.queue(plan, "chat:m-1", Set.of(ben, maya), "Anna: hi", PushTargetType.CHAT, null);

        UUID bens = PushQueue.keyOf("chat:m-1", ben);
        verify(outbox).enqueue(eq(bens), eq("aa".repeat(32)), eq(ben), eq(plan), eq("Lisbon"), eq("Anna: hi"),
                eq(PushTargetType.CHAT), eq(null), any());
        verify(outbox).enqueue(eq(bens), eq("bb".repeat(32)), eq(ben), any(), any(), any(), any(), any(), any());
        verify(outbox, times(3)).enqueue(any(), anyString(), any(), any(), any(), any(), any(), any(), any());
        assertThat(PushQueue.keyOf("chat:m-1", ben)).isEqualTo(bens).isNotEqualTo(PushQueue.keyOf("chat:m-1", maya));
    }

    @Test
    void mutedOrAlreadyQueuedRecipientsAreSkipped() {
        when(mutes.mutedAmong(eq(plan), anyCollection())).thenReturn(Set.of(maya));
        when(dedupe.firstTime(eq(PushQueue.keyOf("chat:m-1", ben)), any())).thenReturn(false);   // a replay

        queue.queue(plan, "chat:m-1", Set.of(ben, maya), "Anna: hi", PushTargetType.CHAT, null);

        verify(outbox, never()).enqueue(any(), anyString(), any(), any(), any(), any(), any(), any(), any());
    }

    @Test
    void nothingWhenPushesAreOffOrThePlanIsGone() {
        when(titles.titlesOf(List.of(plan))).thenReturn(Map.of());
        queue.queue(plan, "chat:m-1", Set.of(ben), "Anna: hi", PushTargetType.CHAT, null);

        when(sender.enabled()).thenReturn(false);
        queue.queue(plan, "chat:m-2", Set.of(ben), "Anna: hi", PushTargetType.CHAT, null);

        verify(outbox, never()).enqueue(any(), anyString(), any(), any(), any(), any(), any(), any(), any());
        verify(dedupe, never()).firstTime(any(), any());
    }
}
