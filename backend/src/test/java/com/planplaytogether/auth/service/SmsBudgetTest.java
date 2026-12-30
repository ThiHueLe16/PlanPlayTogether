package com.planplaytogether.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.planplaytogether.common.error.DomainAssertions;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.ratelimit.RedisWindowCounter;
import com.planplaytogether.common.ratelimit.WindowState;
import java.time.Duration;
import org.junit.jupiter.api.Test;

class SmsBudgetTest {

    private final RedisWindowCounter counter = mock(RedisWindowCounter.class);
    private final SmsBudget budget = new SmsBudget(counter, new SmsProperties(SmsProvider.MAIL_CAPTURE, 2));

    @Test
    void withinTheBudgetPasses() {
        when(counter.increment(eq(SmsBudget.KEY), any(Duration.class))).thenReturn(2L);
        assertThatCode(budget::acquire).doesNotThrowAnyException();
    }

    @Test
    void pastTheBudgetSmsIsUnavailableUntilTheHourEnds() {
        when(counter.increment(eq(SmsBudget.KEY), any(Duration.class))).thenReturn(3L);
        when(counter.secondsUntilReset(eq(SmsBudget.KEY), any(Duration.class))).thenReturn(1_200L);

        DomainAssertions.assertDomainError(budget::acquire, ErrorCode.SMS_UNAVAILABLE)
                .satisfies(e -> assertThat(((DomainException) e).details().get(DomainException.RETRY_AFTER_SECONDS))
                        .isEqualTo(1_200L));
    }

    @Test
    void checkingAvailabilityNeverCounts() {
        when(counter.state(eq(SmsBudget.KEY), any(Duration.class))).thenReturn(new WindowState(1, 900));
        assertThatCode(budget::checkAvailable).doesNotThrowAnyException();

        when(counter.state(eq(SmsBudget.KEY), any(Duration.class))).thenReturn(new WindowState(0, WindowState.EXPIRED));
        assertThatCode(budget::checkAvailable).doesNotThrowAnyException();

        verify(counter, never()).increment(any(), any());
    }

    @Test
    void aUsedUpBudgetIsRefusedByTheCheckToo() {
        when(counter.state(eq(SmsBudget.KEY), any(Duration.class))).thenReturn(new WindowState(2, 900));

        DomainAssertions.assertDomainError(budget::checkAvailable, ErrorCode.SMS_UNAVAILABLE)
                .satisfies(e -> assertThat(((DomainException) e).details().get(DomainException.RETRY_AFTER_SECONDS))
                        .isEqualTo(900L));
    }
}
