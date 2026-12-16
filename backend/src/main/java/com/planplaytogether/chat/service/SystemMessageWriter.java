package com.planplaytogether.chat.service;

import com.planplaytogether.chat.domain.ChatRefType;
import com.planplaytogether.chat.repository.ChatMessageRepository;
import com.planplaytogether.common.error.ConstraintViolations;
import com.planplaytogether.common.id.UuidV7;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Component;

/**
 * Writes one SYSTEM message per domain event occurrence and broadcasts it after commit. {@code sourceKey} names the
 * occurrence (e.g. {@code "settlement:<id>:CONFIRMED"}); its name-based UUID fills {@code source_event_id}, so a
 * redelivered event is a no-op. Runs inside the listener's own transaction.
 */
@Component
public class SystemMessageWriter {

    private static final Logger log = LoggerFactory.getLogger(SystemMessageWriter.class);
    private static final String SAVEPOINT = "chat_system_message";
    private static final String PLAN_FK = "chat_messages_plan_id_fkey";

    private final ChatMessageRepository messages;
    private final ChatMessageViewAssembler views;
    private final ChatBroadcaster broadcaster;
    private final Clock clock;

    public SystemMessageWriter(ChatMessageRepository messages, ChatMessageViewAssembler views,
            ChatBroadcaster broadcaster, Clock clock) {
        this.messages = messages;
        this.views = views;
        this.broadcaster = broadcaster;
        this.clock = clock;
    }

    public void write(UUID planId, String sourceKey, String body, ChatRefType refType, UUID refId) {
        UUID id = UuidV7.generate();
        UUID sourceEventId = UUID.nameUUIDFromBytes(sourceKey.getBytes(StandardCharsets.UTF_8));
        boolean inserted;
        messages.savepoint(SAVEPOINT);
        try {
            inserted = messages.insertSystemMessage(id, planId, body, refType, refId, sourceEventId,
                    clock.instant().truncatedTo(ChronoUnit.MICROS));
            messages.release(SAVEPOINT);
        } catch (DataIntegrityViolationException ex) {
            if (!ConstraintViolations.isViolationOf(ex, PLAN_FK)) {
                throw ex;
            }
            // The plan was purged before the event was handled: nothing to post to. The savepoint keeps the
            // listener's transaction usable, so Modulith still records the event as handled.
            messages.rollbackTo(SAVEPOINT);
            log.info("SYSTEM message for purged plan {} skipped", planId);
            return;
        }
        if (inserted) {
            broadcaster.messageAfterCommit(planId, views.one(id));
        }
    }
}
