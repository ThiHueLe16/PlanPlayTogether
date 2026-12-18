package com.planplaytogether.auth.service;

import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.common.security.SecretGenerator;
import com.planplaytogether.auth.domain.OtpChallenge;
import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.auth.repository.OtpChallengeRepository;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.net.InetAddress;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;

/**
 * {@code POST /auth/otp/request}: validates the identifier, applies the limits (per client address, per identifier,
 * and for SMS the global hourly budget), stores a new challenge (code and magic token hashed) and delivers it;
 * earlier open challenges of the identifier are closed. The answer is the same whether or not an account exists, so
 * the endpoint does not reveal who is registered. Not transactional: the challenge is committed before the slow send.
 */
@Service
public class OtpChallengeService {

    private final IdentifierNormalizer normalizer;
    private final OtpSendRateLimiter rateLimiter;
    private final OtpIpRateLimiter ipLimiter;
    private final SmsBudget smsBudget;
    private final SecretGenerator secrets;
    private final OtpCodeHasher codeHasher;
    private final TokenHasher tokenHasher;
    private final OtpChallengeRepository challenges;
    private final EmailOtpSender emailSender;
    /** {@code Retry-After} of {@code 503 SMS_UNAVAILABLE}. */
    static final int SMS_RETRY_AFTER_SECONDS = 30;

    private final SmsSender smsSender;
    private final OtpProperties properties;
    private final Clock clock;

    public OtpChallengeService(IdentifierNormalizer normalizer, OtpSendRateLimiter rateLimiter,
            OtpIpRateLimiter ipLimiter, SmsBudget smsBudget, SecretGenerator secrets, OtpCodeHasher codeHasher,
            TokenHasher tokenHasher, OtpChallengeRepository challenges, EmailOtpSender emailSender, SmsSender smsSender,
            OtpProperties properties, Clock clock) {
        this.normalizer = normalizer;
        this.rateLimiter = rateLimiter;
        this.ipLimiter = ipLimiter;
        this.smsBudget = smsBudget;
        this.secrets = secrets;
        this.codeHasher = codeHasher;
        this.tokenHasher = tokenHasher;
        this.challenges = challenges;
        this.emailSender = emailSender;
        this.smsSender = smsSender;
        this.properties = properties;
        this.clock = clock;
    }

    /**
     * The client's address counts first, before the identifier is even read: a client spraying numbers or junk uses
     * up its own allowance, not the identifiers'. A used-up SMS budget refuses before the identifier's sends are counted;
     * the budget itself counts last, only for codes about to be sent.
     */
    public IssuedOtpChallenge request(OtpChannel channel, String rawIdentifier, InetAddress client) {
        if (channel == OtpChannel.SMS && !smsSender.available()) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "Sign-in by SMS is not available yet. Use email.",
                    Map.of("fieldErrors", List.of(new FieldErrorDetail("channel", "SMS is not available"))));
        }
        ipLimiter.acquire(client);
        String identifier = normalizer.normalize(channel, rawIdentifier);
        if (channel == OtpChannel.SMS) {
            smsBudget.checkAvailable();   // a paused budget must not use up the user's own sends
        }
        rateLimiter.acquire(channel, identifier);
        if (channel == OtpChannel.SMS) {
            smsBudget.acquire();
        }

        String code = secrets.sixDigitCode();
        String magicToken = channel == OtpChannel.EMAIL ? secrets.urlSafeToken() : null;
        Instant now = clock.instant();
        Instant expiresAt = now.plus(properties.ttl());
        OtpChallenge challenge = challenges.save(new OtpChallenge(channel, identifier, codeHasher.hash(code),
                magicToken == null ? null : tokenHasher.sha256Hex(magicToken), now, expiresAt));
        try {
            switch (channel) {
                case EMAIL -> emailSender.send(identifier, code, magicToken);
                case SMS -> sendSms(identifier, code);
            }
        } catch (RuntimeException ex) {
            // Nobody got this code, so it must never work; the previous code (if any) stays valid.
            challenges.close(challenge.getId(), clock.instant());
            throw ex;
        }
        // Only the newest code works from now on: earlier challenges can no longer be guessed at.
        challenges.closeEarlierChallenges(channel, identifier, challenge.getId(), now, clock.instant());
        return new IssuedOtpChallenge(challenge.getId(), expiresAt);
    }

    /**
     * A refused number → {@code 400 VALIDATION_FAILED} on {@code identifier}; the provider failing →
     * {@code 503 SMS_UNAVAILABLE} (the app offers email). The send slot stays used either way (it slows SMS pumping
     * and number probing). The exceptions are neither logged nor chained here on purpose: the sender logged what is
     * safe to log, and a cause could carry the number.
     */
    private void sendSms(String phoneE164, String code) {
        try {
            smsSender.send(phoneE164, "Your PlanPlayTogether code is %s. It expires in %d minutes. Don't share it."
                    .formatted(code, properties.ttl().toMinutes()));
        } catch (SmsRecipientRejectedException ex) {
            throw DomainException.invalidField("identifier", "this number can't receive our SMS");
        } catch (SmsDeliveryException ex) {
            throw new DomainException(ErrorCode.SMS_UNAVAILABLE,
                    "We couldn't send the SMS right now. Try again in a moment or use email.",
                    Map.of(DomainException.RETRY_AFTER_SECONDS, SMS_RETRY_AFTER_SECONDS));
        }
    }
}
