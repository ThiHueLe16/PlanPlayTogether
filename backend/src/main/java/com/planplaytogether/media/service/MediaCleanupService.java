package com.planplaytogether.media.service;

import com.planplaytogether.media.repository.MediaDeletionRepository;
import com.planplaytogether.media.repository.MediaObjectRepository;
import com.planplaytogether.media.repository.MediaUploadRequestRepository;
import java.time.Clock;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.function.IntSupplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.data.domain.Limit;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * One cleanup run, each step isolated so a failure in one never stops the others:
 * <ol>
 *   <li>remove abandoned uploads (PENDING or never attached, past their TTL), in small chunks; a chunk that fails
 *       (a row still referenced although never attached — a bug in the caller) is retried row by row, and the bad
 *       rows are logged and skipped;</li>
 *   <li>delete queued objects from the bucket, one batch per transaction ({@code FOR UPDATE SKIP LOCKED}, so
 *       instances never delete the same keys twice); keys S3 refuses stay queued, attempt counted, and sink to the
 *       back of the queue (a run makes at most {@value #MAX_BATCHES_PER_RUN} batches);</li>
 *   <li>prune the upload rate-limit log.</li>
 * </ol>
 */
@Service
public class MediaCleanupService {

    private static final Logger log = LoggerFactory.getLogger(MediaCleanupService.class);
    private static final int MAX_BATCHES_PER_RUN = 100;
    private static final int ABANDONED_CHUNK = 50;

    private final MediaObjectRepository media;
    private final MediaDeletionRepository deletions;
    private final MediaUploadRequestRepository requests;
    private final ObjectStorage storage;
    private final MediaProperties properties;
    private final TransactionTemplate transaction;
    private final Clock clock;

    public MediaCleanupService(MediaObjectRepository media, MediaDeletionRepository deletions,
            MediaUploadRequestRepository requests, ObjectStorage storage, MediaProperties properties,
            PlatformTransactionManager transactionManager, Clock clock) {
        this.media = media;
        this.deletions = deletions;
        this.requests = requests;
        this.storage = storage;
        this.properties = properties;
        this.transaction = new TransactionTemplate(transactionManager);
        this.clock = clock;
    }

    /** @return how many S3 objects were deleted */
    public int run() {
        Instant now = clock.instant();
        try {
            releaseAbandoned(now);
        } catch (RuntimeException ex) {
            log.error("Releasing abandoned uploads failed; deleting queued objects anyway", ex);
        }
        int deleted = drainQueue();
        try {
            transaction.executeWithoutResult(status ->
                    requests.deleteBefore(now.minus(MediaUploadService.RATE_WINDOW)));
        } catch (RuntimeException ex) {
            log.error("Pruning the upload log failed", ex);
        }
        return deleted;
    }

    private void releaseAbandoned(Instant now) {
        List<UUID> candidates = media.findAbandoned(now.minus(properties.pendingUploadTtl()),
                now.minus(properties.unattachedTtl()), Limit.of(properties.cleanupBatchSize() * MAX_BATCHES_PER_RUN));
        int released = 0;
        for (int from = 0; from < candidates.size(); from += ABANDONED_CHUNK) {
            List<UUID> chunk = candidates.subList(from, Math.min(from + ABANDONED_CHUNK, candidates.size()));
            try {
                released += inTransaction(() -> deletions.releaseIfUnattached(chunk));
            } catch (RuntimeException chunkFailed) {
                for (UUID id : chunk) {
                    try {
                        released += inTransaction(() -> deletions.releaseIfUnattached(List.of(id)));
                    } catch (RuntimeException rowFailed) {
                        log.error("Upload {} is unattached but still referenced; skipped", id, rowFailed);
                    }
                }
            }
        }
        if (released > 0) {
            log.info("Released {} abandoned uploads", released);
        }
    }

    private int drainQueue() {
        int deleted = 0;
        for (int batch = 0; batch < MAX_BATCHES_PER_RUN; batch++) {
            Integer done;
            try {
                done = transaction.execute(status -> deleteBatch());
            } catch (RuntimeException ex) {
                log.error("Deleting queued objects failed; retrying next run", ex);
                break;
            }
            if (done == null || done < 0) {
                break;
            }
            deleted += done;
        }
        return deleted;
    }

    /** @return objects deleted, or -1 when nothing (more) can be done this run */
    private int deleteBatch() {
        List<String> keys = deletions.lockBatch(Math.min(properties.cleanupBatchSize(), 1000));
        if (keys.isEmpty()) {
            return -1;
        }
        Set<String> failed = storage.delete(keys);
        List<String> done = new ArrayList<>(keys);
        done.removeAll(failed);
        deletions.delete(done);
        deletions.countAttempt(failed);
        if (!failed.isEmpty()) {
            log.warn("S3 refused to delete {} of {} objects; they stay queued", failed.size(), keys.size());
            // Failed keys now sort behind untried ones, so the next batch makes progress if anything can.
        }
        return done.size();
    }

    private int inTransaction(IntSupplier work) {
        Integer result = transaction.execute(status -> work.getAsInt());
        return result == null ? 0 : result;
    }
}
