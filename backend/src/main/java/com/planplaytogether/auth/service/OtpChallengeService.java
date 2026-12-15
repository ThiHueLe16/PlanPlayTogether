package com.planplaytogether.auth.service;

import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.common.security.SecretGenerator;
import com.planplaytogether.auth.domain.OtpChallenge;
import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.auth.repository.OtpChallengeRepository;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import org.springframework.stereotype.Service;

/**
 * {@code POST /auth/otp/request}: validates the identifier, applies the send limit, stores a new challenge (code and
 * magic token hashed) and delivers it; earlier open challenges of the identifier are closed. The answer is the same whether or not an account exists, so the endpoint
 * does not reveal who is registered. Not transactional: the challenge is committed before the slow send.
 */
@Service
public class OtpChallengeService {

    private final IdentifierNormalizer normalizer;
    private final OtpSendRateLimiter rateLimiter;
    private final SecretGenerator secrets;
    private final OtpCodeHasher codeHasher;
    private final TokenHasher tokenHasher;
    private final OtpChallengeRepository challenges;
    private final EmailOtpSender emailSender;
    private final SmsSender smsSender;
    private final OtpProperties properties;
    private final Clock clock;

    public OtpChallengeService(IdentifierNormalizer normalizer, OtpSendRateLimiter rateLimiter,
            SecretGenerator secrets, OtpCodeHasher codeHasher, TokenHasher tokenHasher,
            OtpChallengeRepository challenges, EmailOtpSender emailSender, SmsSender smsSender,
            OtpProperties properties, Clock clock) {
        this.normalizer = normalizer;
        this.rateLimiter = rateLimiter;
        this.secrets = secrets;
        this.codeHasher = codeHasher;
        this.tokenHasher = tokenHasher;
        this.challenges = challenges;
        this.emailSender = emailSender;
        this.smsSender = smsSender;
        this.properties = properties;
        this.clock = clock;
    }

    public IssuedOtpChallenge request(OtpChannel channel, String rawIdentifier) {
        if (channel == OtpChannel.SMS && !smsSender.available()) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "Sign-in by SMS is not available yet. Use email.",
                    Map.of("fieldErrors", List.of(new FieldErrorDetail("channel", "SMS is not available"))));
        }
        String identifier = normalizer.normalize(channel, rawIdentifier);
        rateLimiter.acquire(channel, identifier);

        String code = secrets.sixDigitCode();
        String magicToken = channel == OtpChannel.EMAIL ? secrets.urlSafeToken() : null;
        Instant now = clock.instant();
        Instant expiresAt = now.plus(properties.ttl());
        // Only the newest code works: earlier challenges can no longer be guessed at.
        challenges.closeOpenChallenges(channel, identifier, now);
        OtpChallenge challenge = challenges.save(new OtpChallenge(channel, identifier, codeHasher.hash(code),
                magicToken == null ? null : tokenHasher.sha256Hex(magicToken), now, expiresAt));

        switch (channel) {
            case EMAIL -> emailSender.send(identifier, code, magicToken);
            case SMS -> smsSender.send(identifier, "Your PlanPlayTogether code is %s. It expires in %d minutes. Don't share it."
                    .formatted(code, properties.ttl().toMinutes()));
        }
        return new IssuedOtpChallenge(challenge.getId(), expiresAt);
    }
}
