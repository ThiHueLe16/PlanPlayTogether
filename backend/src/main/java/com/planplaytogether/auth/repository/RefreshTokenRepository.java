package com.planplaytogether.auth.repository;

import com.planplaytogether.auth.domain.RefreshToken;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/** Refresh tokens, looked up by SHA-256 hash only. */
public interface RefreshTokenRepository extends JpaRepository<RefreshToken, UUID> {

    /** Row-locks the token so two concurrent refreshes with it are serialized (the second sees it revoked). */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select t from RefreshToken t where t.tokenHash = :tokenHash")
    Optional<RefreshToken> findByTokenHashForUpdate(String tokenHash);

    Optional<RefreshToken> findByTokenHash(String tokenHash);

    @Modifying
    @Query("update RefreshToken t set t.revokedAt = :now where t.familyId = :familyId and t.revokedAt is null")
    int revokeFamily(UUID familyId, Instant now);

    /**
     * Deletes tokens that expired before {@code cutoff} and are either revoked (rotated away or logged out) or belong
     * to a family whose newest token expired too. A revoked token still within its lifetime is kept: presenting it is
     * how reuse of a stolen token is detected. Past its expiry it signs no one in either way ({@code 401}), so keeping
     * it would only let a long-lived family grow by one row per refresh.
     */
    @Modifying
    @Query(value = """
            DELETE FROM refresh_tokens r
            WHERE r.expires_at < :cutoff
              AND (r.revoked_at IS NOT NULL
                   OR NOT EXISTS (SELECT 1 FROM refresh_tokens s
                                  WHERE s.family_id = r.family_id AND s.expires_at >= :cutoff))""",
            nativeQuery = true)
    int deleteExpired(Instant cutoff);
}
