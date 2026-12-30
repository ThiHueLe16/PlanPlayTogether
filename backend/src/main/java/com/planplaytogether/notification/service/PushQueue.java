package com.planplaytogether.notification.service;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushTargetType;
import com.planplaytogether.notification.repository.PlanPushMuteRepository;
import com.planplaytogether.notification.repository.PushDedupeRepository;
import com.planplaytogether.notification.repository.PushDeviceRepository;
import com.planplaytogether.notification.repository.PushOutboxRepository;
import com.planplaytogether.plan.PlanTitles;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Component;
import org.springframework.transaction.annotation.Transactional;

/**
 * Queues a notification for each recipient device: the plan's title as the title; members who muted the plan or
 * have no device left out (mutes are checked again at sending). {@code sourceKey} names the change; with the
 * recipient it makes the notification's id and dedupe key, so a replayed event queues nothing twice. Does nothing
 * while pushes are off.
 */
@Component
public class PushQueue {

    private final PushOutboxRepository outbox;
    private final PushDedupeRepository dedupe;
    private final PushDeviceRepository devices;
    private final PlanPushMuteRepository mutes;
    private final PlanTitles titles;
    private final PushSender sender;
    private final Clock clock;

    public PushQueue(PushOutboxRepository outbox, PushDedupeRepository dedupe, PushDeviceRepository devices,
            PlanPushMuteRepository mutes, PlanTitles titles, PushSender sender, Clock clock) {
        this.outbox = outbox;
        this.dedupe = dedupe;
        this.devices = devices;
        this.mutes = mutes;
        this.titles = titles;
        this.sender = sender;
        this.clock = clock;
    }

    /** Pushes are on: worth building texts for. */
    public boolean active() {
        return sender.enabled();
    }

    @Transactional
    public void queue(UUID planId, String sourceKey, Collection<UUID> recipients, String body,
            PushTargetType targetType, UUID targetId) {
        if (!active() || recipients.isEmpty()) {
            return;
        }
        Map<UUID, List<PushDevice>> byUser = devices.devicesOf(recipients);
        if (byUser.isEmpty()) {
            return;
        }
        String title = titles.titlesOf(List.of(planId)).get(planId);
        if (title == null) {
            return;   // purged meanwhile
        }
        Set<UUID> muted = mutes.mutedAmong(planId, byUser.keySet());
        Instant now = clock.instant();
        for (var entry : byUser.entrySet()) {
            UUID recipient = entry.getKey();
            UUID key = keyOf(sourceKey, recipient);
            if (muted.contains(recipient) || !dedupe.firstTime(key, now)) {
                continue;
            }
            for (PushDevice device : entry.getValue()) {
                outbox.enqueue(key, device.token(), recipient, planId, title, body, targetType, targetId, now);
            }
        }
    }

    static UUID keyOf(String sourceKey, UUID recipient) {
        return UUID.nameUUIDFromBytes((sourceKey + ":" + recipient).getBytes(StandardCharsets.UTF_8));
    }
}
