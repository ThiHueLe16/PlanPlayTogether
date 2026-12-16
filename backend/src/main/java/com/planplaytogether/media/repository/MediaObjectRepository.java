package com.planplaytogether.media.repository;

import com.planplaytogether.media.domain.MediaObject;
import jakarta.persistence.LockModeType;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Limit;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

public interface MediaObjectRepository extends JpaRepository<MediaObject, UUID> {

    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select m from MediaObject m where m.id = :id")
    Optional<MediaObject> findForUpdate(UUID id);

    @Query("""
            select new com.planplaytogether.media.repository.MediaUrlRow(m.id, m.objectKey)
            from MediaObject m
            where m.id in :ids and m.status = com.planplaytogether.media.domain.MediaStatus.READY""")
    List<MediaUrlRow> findReady(Collection<UUID> ids);

    /** The uploader's own upload, unlocked (completing it calls S3 before locking anything). */
    Optional<MediaObject> findByIdAndOwnerId(UUID id, UUID ownerId);

    /**
     * PENDING → READY, now stored under {@code finalKey}; @return 0 if it is no longer PENDING (completed by a
     * concurrent call, or removed by the cleanup job).
     */
    @Modifying
    @Query("""
            update MediaObject m set m.status = com.planplaytogether.media.domain.MediaStatus.READY,
                m.objectKey = :finalKey
            where m.id = :id and m.status = com.planplaytogether.media.domain.MediaStatus.PENDING""")
    int markReady(UUID id, String finalKey);

    /** Abandoned uploads, oldest first: never completed by {@code pendingBefore} or never attached by {@code unattachedBefore}. */
    @Query("""
            select m.id from MediaObject m
            where m.attachedAt is null
              and ((m.status = com.planplaytogether.media.domain.MediaStatus.PENDING and m.createdAt < :pendingBefore)
                or (m.status = com.planplaytogether.media.domain.MediaStatus.READY and m.createdAt < :unattachedBefore))
            order by m.createdAt, m.id""")
    List<UUID> findAbandoned(Instant pendingBefore, Instant unattachedBefore, Limit limit);
}
