package com.planplaytogether.plan.service;

import com.planplaytogether.plan.PlanMediaKeys;
import com.planplaytogether.plan.PlanPurgedEvent;
import com.planplaytogether.plan.repository.DuePlan;
import com.planplaytogether.plan.repository.PlanPurgeRepository;
import java.time.Clock;
import java.time.Instant;
import java.util.HashSet;
import java.util.List;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.ObjectProvider;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Hard-deletes plans whose restore window has ended, one transaction per plan: lock it ({@code SKIP LOCKED}),
 * collect its S3 keys ({@link PlanMediaKeys}), write a tombstone, {@code SET CONSTRAINTS ALL DEFERRED} +
 * {@code DELETE FROM plans} (children cascade), publish {@link PlanPurgedEvent}. A plan that fails is logged and
 * skipped for the rest of the run, so it cannot block the others. Then drops tombstones past their retention.
 */
@Service
public class PlanPurgeService {

    private static final Logger log = LoggerFactory.getLogger(PlanPurgeService.class);

    private final PlanPurgeRepository purges;
    private final ObjectProvider<PlanMediaKeys> mediaKeys;
    private final ApplicationEventPublisher events;
    private final TransactionTemplate transaction;
    private final PlanProperties properties;
    private final Clock clock;

    public PlanPurgeService(PlanPurgeRepository purges, ObjectProvider<PlanMediaKeys> mediaKeys,
            ApplicationEventPublisher events, PlatformTransactionManager transactionManager,
            PlanProperties properties, Clock clock) {
        this.purges = purges;
        this.mediaKeys = mediaKeys;
        this.events = events;
        this.transaction = new TransactionTemplate(transactionManager);
        this.properties = properties;
        this.clock = clock;
    }

    /** @return how many plans were purged; at most {@code ppt.plans.purge-batch-size} plans are tried per run. */
    public int purgeDue() {
        Set<UUID> failed = new HashSet<>();
        int purged = 0;
        while (purged + failed.size() < properties.purgeBatchSize()) {   // attempts, not only successes
            Optional<DuePlan> done;
            int failedBefore = failed.size();
            try {
                done = transaction.execute(status -> purgeNext(failed));
            } catch (RuntimeException ex) {
                if (failed.size() == failedBefore) {
                    throw ex;   // not a plan-specific failure (e.g. the database is down): stop this run
                }
                continue;       // purgeNext recorded the plan in `failed`; try the next one
            }
            if (done == null || done.isEmpty()) {
                break;
            }
            purged++;
        }
        Instant cutoff = clock.instant().minus(properties.tombstoneRetention());
        transaction.executeWithoutResult(status -> purges.deleteTombstonesPurgedBefore(cutoff));
        return purged;
    }

    private Optional<DuePlan> purgeNext(Set<UUID> failed) {
        Instant now = clock.instant();
        Optional<DuePlan> due = purges.lockNextDue(now, failed);
        if (due.isEmpty()) {
            return due;
        }
        UUID planId = due.get().id();
        try {
            PlanMediaKeys source = mediaKeys.getIfAvailable();
            List<String> objectKeys = source == null ? List.of() : List.copyOf(source.objectKeysOf(planId));
            purges.hardDelete(due.get(), now);
            events.publishEvent(new PlanPurgedEvent(planId, objectKeys));
            log.info("Purged plan {} ({} media objects to delete)", planId, objectKeys.size());
            return due;
        } catch (RuntimeException ex) {
            failed.add(planId);
            log.error("Purging plan {} failed; skipped until the next run", planId, ex);
            throw ex;
        }
    }
}
