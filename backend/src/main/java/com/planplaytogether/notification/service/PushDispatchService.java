package com.planplaytogether.notification.service;

import com.planplaytogether.notification.domain.PushMessage;
import com.planplaytogether.notification.domain.PushResult;
import com.planplaytogether.notification.repository.PushDeviceRepository;
import com.planplaytogether.notification.repository.PushOutboxRepository;
import com.planplaytogether.notification.repository.PushOutboxRow;
import com.planplaytogether.plan.PlanMembershipQuery;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * Sends what is due in {@code push_outbox}: a batch is claimed with a lease in one short statement, then each row is
 * sent with no transaction open and settled on its own (deleted, or rescheduled with backoff
 * {@code retry-delay} × 2^attempts, capped). Dropped unsent: the recipient muted the plan or is no longer an active
 * member; after {@code max-attempts}; a notification the provider rejects. A token the provider calls invalid is
 * forgotten with its queued rows. Refused credentials stop the run and hand the rest of the batch back unchanged.
 */
@Service
public class PushDispatchService {

    /** Batches per run, so one run can't go on forever while new notifications keep arriving. */
    static final int MAX_BATCHES_PER_RUN = 20;
    /** How long claimed rows are left alone; a crash mid-batch resends them after this. */
    static final Duration LEASE = Duration.ofMinutes(2);

    private static final Logger log = LoggerFactory.getLogger(PushDispatchService.class);

    private final PushOutboxRepository outbox;
    private final PushDeviceRepository devices;
    private final PushSender sender;
    private final PlanMembershipQuery members;
    private final PushProperties properties;
    private final Clock clock;

    public PushDispatchService(PushOutboxRepository outbox, PushDeviceRepository devices, PushSender sender,
            PlanMembershipQuery members, PushProperties properties, Clock clock) {
        this.outbox = outbox;
        this.devices = devices;
        this.sender = sender;
        this.members = members;
        this.properties = properties;
        this.clock = clock;
    }

    /** Returns how many rows were handled (sent, dropped or rescheduled). */
    public int dispatchDue() {
        if (!sender.enabled()) {
            return 0;
        }
        int handled = 0;
        for (int batch = 0; batch < MAX_BATCHES_PER_RUN; batch++) {
            Instant now = clock.instant();
            List<PushOutboxRow> rows = outbox.claimDue(now, now.plus(LEASE), properties.batchSize());
            if (rows.isEmpty()) {
                break;
            }
            int done = dispatch(rows, now);
            handled += done;
            if (done < rows.size()) {
                break;   // the provider refused us: try again next run
            }
        }
        return handled;
    }

    /** Rows settled; fewer than given when the provider refused our credentials (the rest was handed back). */
    private int dispatch(List<PushOutboxRow> rows, Instant now) {
        Map<UUID, Set<UUID>> activeByPlan = new HashMap<>();
        for (int i = 0; i < rows.size(); i++) {
            PushOutboxRow row = rows.get(i);
            Set<UUID> active = activeByPlan.computeIfAbsent(row.planId(), members::activeMemberIds);
            if (row.muted() || !active.contains(row.userId())) {
                outbox.delete(row.id());
                continue;
            }
            PushResult result = send(row);
            switch (result) {
                case PushResult.Sent sent -> outbox.delete(row.id());
                case PushResult.Unregistered gone -> {
                    devices.forget(row.device().token(), gone.at());
                    outbox.delete(row.id());   // also when the device re-registered since: this send failed
                }
                case PushResult.Rejected rejected -> {
                    log.warn("Push notification {} rejected by the provider: {}", row.id(), rejected.reason());
                    outbox.delete(row.id());
                }
                case PushResult.Retry retry -> retryOrDrop(row, retry.retryAfter(), now);
                case PushResult.ProviderFailure failure -> {
                    log.error("Push provider refused our credentials: {}", failure.reason());
                    outbox.release(rows.subList(i, rows.size()).stream().map(PushOutboxRow::id).toList(),
                            now.plus(properties.retryDelay()));
                    return i;
                }
            }
        }
        return rows.size();
    }

    private void retryOrDrop(PushOutboxRow row, Duration retryAfter, Instant now) {
        if (row.attempts() + 1 >= properties.maxAttempts()) {
            log.warn("Push notification {} dropped after {} attempts", row.id(), row.attempts() + 1);
            outbox.delete(row.id());
            return;
        }
        Duration delay = backoff(row.attempts());
        if (retryAfter != null && retryAfter.compareTo(delay) > 0) {
            delay = retryAfter;
        }
        outbox.retryAt(row.id(), now.plus(delay));
    }

    private PushResult send(PushOutboxRow row) {
        PushMessage message = new PushMessage(row.title(), row.body(), row.planId(), row.targetType(),
                row.targetId(), row.notificationId());
        try {
            return sender.send(row.device(), message);
        } catch (RuntimeException ex) {
            // The type only: a provider's message could carry the token.
            log.warn("Push send failed: {}", ex.getClass().getSimpleName());
            return new PushResult.Retry(null);
        }
    }

    Duration backoff(int attempts) {
        Duration delay = properties.retryDelay().multipliedBy(1L << Math.min(attempts, 20));
        return delay.compareTo(properties.maxRetryDelay()) > 0 ? properties.maxRetryDelay() : delay;
    }
}
