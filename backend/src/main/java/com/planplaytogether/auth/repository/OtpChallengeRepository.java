package com.planplaytogether.auth.repository;

import com.planplaytogether.auth.domain.OtpChallenge;
import com.planplaytogether.auth.domain.OtpChannel;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.transaction.annotation.Transactional;

/**
 * OTP challenges. The two UPDATEs are the concurrency guards: each commits on its own, so a counted attempt stays
 * counted even when the code then turns out wrong.
 */
public interface OtpChallengeRepository extends JpaRepository<OtpChallenge, UUID> {

    Optional<OtpChallenge> findByMagicTokenHash(String magicTokenHash);

    /** Counts one code attempt if the challenge is still open; @return 1 if counted, 0 if closed/exhausted. */
    @Transactional
    @Modifying
    @Query("""
            update OtpChallenge c set c.attempts = c.attempts + 1
            where c.id = :id and c.consumedAt is null and c.expiresAt > :now and c.attempts < :maxAttempts""")
    int reserveAttempt(UUID id, int maxAttempts, Instant now);

    /** Marks the challenge used; @return 1 for exactly one caller, 0 if already consumed or expired. */
    @Transactional
    @Modifying
    @Query("""
            update OtpChallenge c set c.consumedAt = :now
            where c.id = :id and c.consumedAt is null and c.expiresAt > :now""")
    int consume(UUID id, Instant now);

    /** Closes every still-open challenge of this identifier; called before issuing a new one (only the newest works). */
    @Transactional
    @Modifying
    @Query("""
            update OtpChallenge c set c.consumedAt = :now
            where c.channel = :channel and c.identifier = :identifier and c.consumedAt is null and c.expiresAt > :now""")
    int closeOpenChallenges(OtpChannel channel, String identifier, Instant now);
}
