package com.planplaytogether.notification.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushEnvironment;
import com.planplaytogether.notification.domain.PushResult;
import com.planplaytogether.notification.domain.PushTargetType;
import com.planplaytogether.notification.repository.PushDeviceRepository;
import com.planplaytogether.notification.repository.PushOutboxRepository;
import com.planplaytogether.notification.repository.PushOutboxRow;
import com.planplaytogether.plan.PlanMembershipQuery;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** What happens to a claimed row for each provider answer. */
class PushDispatchServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-18T10:00:00Z");

    private final UUID plan = UUID.randomUUID();
    private final UUID anna = UUID.randomUUID();
    private final PushOutboxRepository outbox = mock(PushOutboxRepository.class);
    private final PushDeviceRepository devices = mock(PushDeviceRepository.class);
    private final PushSender sender = mock(PushSender.class);
    private final PlanMembershipQuery members = mock(PlanMembershipQuery.class);
    private final PushDispatchService dispatch = new PushDispatchService(outbox, devices, sender, members,
            new PushProperties(PushProvider.LOG, 100, 3, Duration.ofSeconds(30), Duration.ofHours(1), 10,
                    Duration.ofDays(7)),
            Clock.fixed(NOW, ZoneOffset.UTC));

    @BeforeEach
    void setUp() {
        when(sender.enabled()).thenReturn(true);
        when(members.activeMemberIds(plan)).thenReturn(Set.of(anna));
    }

    private PushOutboxRow row(long id, int attempts, boolean muted, UUID user) {
        return new PushOutboxRow(id, UUID.randomUUID(), new PushDevice("ab".repeat(32), PushEnvironment.SANDBOX),
                user, plan, "Lisbon", "Hello", PushTargetType.PLAN, null, attempts, muted);
    }

    private void claims(PushOutboxRow... rows) {
        when(outbox.claimDue(any(), any(), anyInt())).thenReturn(List.of(rows)).thenReturn(List.of());
    }

    @Test
    void aSentRowIsDeleted() {
        claims(row(1, 0, false, anna));
        when(sender.send(any(), any())).thenReturn(PushResult.SENT);

        assertThat(dispatch.dispatchDue()).isEqualTo(1);
        verify(outbox).delete(1);
    }

    @Test
    void mutedOrFormerMembersGetNothing() {
        claims(row(1, 0, true, anna), row(2, 0, false, UUID.randomUUID()));

        dispatch.dispatchDue();

        verify(sender, never()).send(any(), any());
        verify(outbox).delete(1);
        verify(outbox).delete(2);
    }

    @Test
    void anInvalidTokenIsForgotten() {
        Instant gone = NOW.minusSeconds(60);
        claims(row(1, 0, false, anna));
        when(sender.send(any(), any())).thenReturn(new PushResult.Unregistered(gone));

        dispatch.dispatchDue();

        verify(devices).forget("ab".repeat(32), gone);
        verify(outbox).delete(1);
    }

    @Test
    void aFailureIsRetriedWithBackoffOrTheProvidersWishThenDropped() {
        claims(row(1, 1, false, anna), row(2, 0, false, anna), row(3, 2, false, anna));
        when(sender.send(any(), any())).thenReturn(new PushResult.Retry(null), new PushResult.Retry(
                Duration.ofMinutes(10))).thenThrow(new IllegalStateException("boom"));

        dispatch.dispatchDue();

        verify(outbox).retryAt(1, NOW.plus(Duration.ofSeconds(60)));   // 30 s × 2^1
        verify(outbox).retryAt(2, NOW.plus(Duration.ofMinutes(10)));   // longer than 30 s: the provider wins
        verify(outbox).delete(3);                                       // third attempt of 3
    }

    @Test
    void aRejectedNotificationIsDroppedUnretried() {
        claims(row(1, 0, false, anna));
        when(sender.send(any(), any())).thenReturn(new PushResult.Rejected("PayloadTooLarge"));

        dispatch.dispatchDue();

        verify(outbox).delete(1);
        verify(outbox, never()).retryAt(anyLong(), any());
    }

    @Test
    void refusedCredentialsStopTheRunAndHandTheRestBack() {
        claims(row(1, 0, false, anna), row(2, 0, false, anna));
        when(sender.send(any(), any())).thenReturn(new PushResult.ProviderFailure("ExpiredProviderToken"));

        assertThat(dispatch.dispatchDue()).isZero();

        verify(outbox).release(List.of(1L, 2L), NOW.plus(Duration.ofSeconds(30)));
        verify(outbox, never()).retryAt(anyLong(), any());
        verify(outbox, never()).claimDue(eq(NOW), any(), eq(1));
    }

    @Test
    void pushesOffSendNothing() {
        when(sender.enabled()).thenReturn(false);

        assertThat(dispatch.dispatchDue()).isZero();
        verify(outbox, never()).claimDue(any(), any(), anyInt());
    }

    @Test
    void theDelayDoublesUpToTheCap() {
        assertThat(dispatch.backoff(0)).isEqualTo(Duration.ofSeconds(30));
        assertThat(dispatch.backoff(3)).isEqualTo(Duration.ofMinutes(4));
        assertThat(dispatch.backoff(7)).isEqualTo(Duration.ofHours(1));
        assertThat(dispatch.backoff(60)).isEqualTo(Duration.ofHours(1));
    }
}
