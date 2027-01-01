package com.planplaytogether.plan.service;

import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.plan.PlanPurgedEvent;
import com.planplaytogether.plan.repository.DuePlan;
import com.planplaytogether.plan.repository.PlanPurgeRepository;
import com.planplaytogether.user.UserAccounts;
import java.time.Clock;
import java.time.Instant;
import java.util.HashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Hard-deletes plans whose restore window has ended, one transaction per plan: lock it ({@code SKIP LOCKED}),
 * queue its media files for deletion ({@link MediaLibrary#releasePlanMedia}, which reads
 * {@code media_objects.plan_id} before the cascade removes the rows), write a tombstone, {@code SET CONSTRAINTS ALL DEFERRED} +
 * {@code DELETE FROM plans} (children cascade), {@code SET CONSTRAINTS ALL IMMEDIATE} (deferred FK checks fail
 * here, not at commit), publish {@link PlanPurgedEvent}. A plan that fails is logged and skipped for the rest of the
 * run, so it cannot block the others. Then drops tombstones past their retention.
 */
@Service
public class PlanPurgeService {

    private static final Logger log = LoggerFactory.getLogger(PlanPurgeService.class);

    private final PlanPurgeRepository purges;
    private final MediaLibrary media;
    private final UserAccounts users;
    private final ApplicationEventPublisher events;
    private final TransactionTemplate transaction;
    private final PlanProperties properties;
    private final Clock clock;

    public PlanPurgeService(PlanPurgeRepository purges, MediaLibrary media, UserAccounts users,
            ApplicationEventPublisher events, PlatformTransactionManager transactionManager,
            PlanProperties properties, Clock clock) {
        this.purges = purges;
        this.media = media;
        this.users = users;
        this.events = events;
        this.transaction = new TransactionTemplate(transactionManager);
        // each plan in its own transaction, even if a caller has one open (one failure must not doom the others)
        this.transaction.setPropagationBehavior(TransactionDefinition.PROPAGATION_REQUIRES_NEW);
        this.properties = properties;
        this.clock = clock;
    }

    /**
     * @return how many plans were purged; at most {@code ppt.plans.purge-batch-size} plans are tried per run. A plan
     *     whose transaction fails (also at commit) is skipped for the rest of the run; a failure before any plan was
     *     locked (e.g. the database is down) ends the run.
     */
    public int purgeDue() {
        Set<UUID> failed = new HashSet<>();
        int purged = 0;
        while (purged + failed.size() < properties.purgeBatchSize()) {   // attempts, not only successes
            AtomicReference<UUID> locked = new AtomicReference<>();
            Optional<DuePlan> done;
            try {
                done = transaction.execute(status -> purgeNext(failed, locked));
            } catch (RuntimeException ex) {
                if (locked.get() == null) {
                    throw ex;
                }
                failed.add(locked.get());
                log.error("Purging plan {} failed; skipped until the next run", locked.get(), ex);
                continue;
            }
            if (done == null || done.isEmpty()) {
                break;
            }
            purged++;
            log.info("Purged plan {}", done.get().id());
        }
        Instant cutoff = clock.instant().minus(properties.tombstoneRetention());
        transaction.executeWithoutResult(status -> purges.deleteTombstonesPurgedBefore(cutoff));
        return purged;
    }

    private Optional<DuePlan> purgeNext(Set<UUID> failed, AtomicReference<UUID> locked) {
        Instant now = clock.instant();
        Optional<DuePlan> due = purges.lockNextDue(now, failed);
        if (due.isEmpty()) {
            return due;
        }
        UUID planId = due.get().id();
        locked.set(planId);
        media.releasePlanMedia(planId);
        List<UUID> guests = purges.guestIds(planId);
        purges.hardDelete(due.get(), now);
        users.deleteOrphanGuests(guests);   // the plan was their only one: nothing refers to them any more
        events.publishEvent(new PlanPurgedEvent(planId));
        return due;
    }
}
