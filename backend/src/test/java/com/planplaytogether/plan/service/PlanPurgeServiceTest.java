package com.planplaytogether.plan.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyCollection;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.plan.PlanMediaKeys;
import com.planplaytogether.plan.PlanPurgedEvent;
import com.planplaytogether.plan.repository.DuePlan;
import com.planplaytogether.plan.repository.PlanPurgeRepository;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.QueryTimeoutException;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.SimpleTransactionStatus;

class PlanPurgeServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-15T03:30:00Z");

    private final PlanPurgeRepository repository = mock(PlanPurgeRepository.class);
    private final ApplicationEventPublisher events = mock(ApplicationEventPublisher.class);
    private final PlatformTransactionManager transactions = mock(PlatformTransactionManager.class);

    @SuppressWarnings("unchecked")
    private final ObjectProvider<PlanMediaKeys> noMediaModule = mock(ObjectProvider.class);

    @Test
    void aFailingPlanIsSkippedAndTheNextOneIsStillPurged() {
        DuePlan broken = due();
        DuePlan fine = due();
        List<Collection<UUID>> skipsSeen = new ArrayList<>();
        when(repository.lockNextDue(eq(NOW), anyCollection())).thenAnswer(call -> {
            Collection<UUID> skip = call.getArgument(1);
            skipsSeen.add(List.copyOf(skip));
            if (!skip.contains(broken.id())) {
                return Optional.of(broken);
            }
            return skipsSeen.stream().filter(s -> s.contains(broken.id())).count() == 1 ? Optional.of(fine)
                    : Optional.empty();
        });
        doThrow(new DataIntegrityViolationException("referenced from another plan"))
                .when(repository).hardDelete(eq(broken), any());

        int purged = service(10).purgeDue();

        assertThat(purged).isEqualTo(1);
        verify(repository).hardDelete(fine, NOW);
        verify(events).publishEvent(new PlanPurgedEvent(fine.id(), List.of()));
        verify(events, never()).publishEvent(new PlanPurgedEvent(broken.id(), List.of()));
        assertThat(skipsSeen.getLast()).containsExactly(broken.id());
        verify(repository).deleteTombstonesPurgedBefore(NOW.minus(Duration.ofDays(90)));
    }

    @Test
    void theBatchSizeCountsAttemptsSoFailuresCannotLoopForever() {
        when(repository.lockNextDue(eq(NOW), anyCollection())).thenAnswer(call -> Optional.of(due()));
        doThrow(new DataIntegrityViolationException("broken")).when(repository).hardDelete(any(), any());

        assertThat(service(3).purgeDue()).isZero();

        verify(repository, times(3)).hardDelete(any(), any());
    }

    @Test
    void aFailureBeforeAnyPlanIsLockedEndsTheRun() {
        when(repository.lockNextDue(eq(NOW), anyCollection())).thenThrow(new QueryTimeoutException("db down"));

        assertThatThrownBy(() -> service(10).purgeDue()).isInstanceOf(QueryTimeoutException.class);
        verify(repository, never()).hardDelete(any(), any());
    }

    @Test
    void stopsWhenNothingIsDue() {
        when(repository.lockNextDue(eq(NOW), anyCollection())).thenReturn(Optional.empty());

        assertThat(service(10).purgeDue()).isZero();
        verify(repository).deleteTombstonesPurgedBefore(any());
    }

    private PlanPurgeService service(int batchSize) {
        when(transactions.getTransaction(any())).thenAnswer(call -> new SimpleTransactionStatus());
        return new PlanPurgeService(repository, noMediaModule, events, transactions,
                new PlanProperties(Duration.ofDays(30), "https://ppt.app/i", batchSize, Duration.ofDays(90)),
                Clock.fixed(NOW, ZoneOffset.UTC));
    }

    private static DuePlan due() {
        return new DuePlan(UUID.randomUUID(), UUID.randomUUID());
    }
}
