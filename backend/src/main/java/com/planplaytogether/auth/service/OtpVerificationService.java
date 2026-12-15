package com.planplaytogether.auth.service;

import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.auth.domain.OtpChallenge;
import com.planplaytogether.auth.repository.OtpChallengeRepository;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import java.time.Clock;
import java.time.Instant;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * {@code POST /auth/otp/verify} and {@code POST /auth/magic-link/verify}.
 * <p>Code check order: refuse while the identifier is locked for too many wrong codes; count the attempt atomically
 * in its own transaction (so parallel guesses cannot exceed the limit, and the count survives a wrong code); compare
 * the BCrypt hash; then consume the challenge and sign in <em>in one transaction</em>, so a failed sign-in does not
 * burn the code. Every verify call, right or wrong, uses one of the challenge's attempts.
 */
@Service
public class OtpVerificationService {

    private final OtpChallengeRepository challenges;
    private final OtpCodeHasher codeHasher;
    private final TokenHasher tokenHasher;
    private final OtpSendRateLimiter sendLimiter;
    private final OtpFailureLimiter failureLimiter;
    private final AuthSessionService sessions;
    private final OtpProperties properties;
    private final TransactionTemplate transaction;
    private final Clock clock;

    public OtpVerificationService(OtpChallengeRepository challenges, OtpCodeHasher codeHasher,
            TokenHasher tokenHasher, OtpSendRateLimiter sendLimiter, OtpFailureLimiter failureLimiter,
            AuthSessionService sessions, OtpProperties properties, PlatformTransactionManager transactionManager,
            Clock clock) {
        this.challenges = challenges;
        this.codeHasher = codeHasher;
        this.tokenHasher = tokenHasher;
        this.sendLimiter = sendLimiter;
        this.failureLimiter = failureLimiter;
        this.sessions = sessions;
        this.properties = properties;
        this.transaction = new TransactionTemplate(transactionManager);
        this.clock = clock;
    }

    public AuthSession verifyCode(UUID challengeId, String code) {
        Instant now = clock.instant();
        OtpChallenge challenge = challenges.findById(challengeId).orElseThrow(OtpVerificationService::wrongCode);
        failureLimiter.checkNotLocked(challenge.getChannel(), challenge.getIdentifier());

        if (challenges.reserveAttempt(challengeId, properties.maxAttempts(), now) == 0) {
            throw closedChallenge(challengeId, now);
        }
        if (!codeHasher.matches(code, challenge.getCodeHash())) {
            failureLimiter.recordFailure(challenge.getChannel(), challenge.getIdentifier());
            int attemptsUsed = challenges.findById(challengeId).map(OtpChallenge::getAttempts)
                    .orElse(properties.maxAttempts());
            throw new DomainException(ErrorCode.OTP_INVALID, "That code is not correct.",
                    Map.of("remainingAttempts", Math.max(0, properties.maxAttempts() - attemptsUsed)));
        }
        return consumeAndSignIn(challenge, now);
    }

    public AuthSession verifyMagicLink(String token) {
        OtpChallenge challenge = challenges.findByMagicTokenHash(tokenHasher.sha256Hex(token))
                .orElseThrow(() -> new DomainException(ErrorCode.OTP_INVALID, "This sign-in link is not valid."));
        return consumeAndSignIn(challenge, clock.instant());
    }

    private AuthSession consumeAndSignIn(OtpChallenge challenge, Instant now) {
        return transaction.execute(status -> {
            if (challenges.consume(challenge.getId(), now) == 0) {
                throw expired();
            }
            return sessions.signIn(challenge.getChannel(), challenge.getIdentifier());
        });
    }

    /** Why a challenge no longer accepts codes: used or expired → {@code OTP_EXPIRED}; out of attempts → 429. */
    private DomainException closedChallenge(UUID challengeId, Instant now) {
        OtpChallenge current = challenges.findById(challengeId).orElseThrow(OtpVerificationService::wrongCode);
        if (current.isConsumed() || current.isExpiredAt(now)) {
            return expired();
        }
        long retryAfter = sendLimiter.secondsUntilNextSend(current.getChannel(), current.getIdentifier());
        return new DomainException(ErrorCode.OTP_TOO_MANY_ATTEMPTS, "Too many wrong codes. Request a new code.",
                Map.of(DomainException.RETRY_AFTER_SECONDS, retryAfter));
    }

    private static DomainException wrongCode() {
        return new DomainException(ErrorCode.OTP_INVALID, "That code is not correct.");
    }

    private static DomainException expired() {
        return new DomainException(ErrorCode.OTP_EXPIRED,
                "This code has expired or was already used. Request a new one.");
    }
}
