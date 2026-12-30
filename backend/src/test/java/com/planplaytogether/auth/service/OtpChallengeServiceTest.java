package com.planplaytogether.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.planplaytogether.auth.domain.OtpChallenge;
import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.auth.repository.OtpChallengeRepository;
import com.planplaytogether.common.error.DomainAssertions;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.security.SecretGenerator;
import com.planplaytogether.common.security.TokenHasher;
import java.net.InetAddress;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** The order of the limits in {@code request}: what each refusal may and may not have counted. */
class OtpChallengeServiceTest {

    private static final String PHONE = "+4915112345678";
    private static final String EMAIL = "anna@example.com";

    private final OtpSendRateLimiter rateLimiter = mock(OtpSendRateLimiter.class);
    private final OtpIpRateLimiter ipLimiter = mock(OtpIpRateLimiter.class);
    private final SmsBudget smsBudget = mock(SmsBudget.class);
    private final OtpChallengeRepository challenges = mock(OtpChallengeRepository.class);
    private final EmailOtpSender emailSender = mock(EmailOtpSender.class);
    private final SmsSender smsSender = mock(SmsSender.class);
    private final OtpProperties properties = mock(OtpProperties.class);
    private final SecretGenerator secrets = mock(SecretGenerator.class);
    private InetAddress client;
    private OtpChallengeService service;

    @BeforeEach
    void setUp() throws Exception {
        client = InetAddress.getByName("198.51.100.7");
        when(smsSender.available()).thenReturn(true);
        when(properties.ttl()).thenReturn(Duration.ofMinutes(10));
        when(secrets.sixDigitCode()).thenReturn("123456");
        when(secrets.urlSafeToken()).thenReturn("token");
        OtpChallenge saved = mock(OtpChallenge.class);
        when(saved.getId()).thenReturn(UUID.randomUUID());
        when(challenges.save(any(OtpChallenge.class))).thenReturn(saved);
        service = new OtpChallengeService(new IdentifierNormalizer(), rateLimiter, ipLimiter, smsBudget, secrets,
                mock(OtpCodeHasher.class), mock(TokenHasher.class), challenges, emailSender, smsSender, properties,
                Clock.fixed(Instant.parse("2026-12-18T10:00:00Z"), ZoneOffset.UTC));
    }

    @Test
    void anInvalidIdentifierCountsForTheAddressButNeverForTheSmsBudget() {
        DomainAssertions.assertFieldError(() -> service.request(OtpChannel.SMS, "not a number", client), "identifier");

        verify(ipLimiter).acquire(client);
        verifyNoInteractions(rateLimiter, smsBudget);
    }

    @Test
    void aRequestOverTheIdentifierLimitSpendsNoSmsBudget() {
        doThrow(new DomainException(ErrorCode.RATE_LIMITED, "slow down"))
                .when(rateLimiter).acquire(OtpChannel.SMS, PHONE);

        DomainAssertions.assertDomainError(() -> service.request(OtpChannel.SMS, PHONE, client), ErrorCode.RATE_LIMITED);

        verify(smsBudget, never()).acquire();
        verify(smsSender, never()).send(anyString(), anyString());
    }

    @Test
    void aUsedUpBudgetRefusesBeforeTheIdentifiersSendsAreCounted() {
        doThrow(new DomainException(ErrorCode.SMS_UNAVAILABLE, "busy")).when(smsBudget).checkAvailable();

        DomainAssertions.assertDomainError(() -> service.request(OtpChannel.SMS, PHONE, client),
                ErrorCode.SMS_UNAVAILABLE);

        verifyNoInteractions(rateLimiter);
        verify(smsBudget, never()).acquire();
    }

    @Test
    void anSmsPassesEveryLimitInOrder() {
        service.request(OtpChannel.SMS, PHONE, client);

        var order = inOrder(ipLimiter, smsBudget, rateLimiter, smsSender);
        order.verify(ipLimiter).acquire(client);
        order.verify(smsBudget).checkAvailable();
        order.verify(rateLimiter).acquire(OtpChannel.SMS, PHONE);
        order.verify(smsBudget).acquire();
        order.verify(smsSender).send(eq(PHONE), anyString());
    }

    @Test
    void emailNeverTouchesTheSmsBudget() {
        assertThat(service.request(OtpChannel.EMAIL, EMAIL, client)).isNotNull();

        verify(rateLimiter).acquire(OtpChannel.EMAIL, EMAIL);
        verifyNoInteractions(smsBudget);
    }

    @Test
    void smsWithoutAProviderCountsNothing() {
        when(smsSender.available()).thenReturn(false);

        DomainAssertions.assertFieldError(() -> service.request(OtpChannel.SMS, PHONE, client), "channel");

        verifyNoInteractions(ipLimiter, rateLimiter, smsBudget);
    }
}
