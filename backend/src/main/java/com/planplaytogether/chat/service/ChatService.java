package com.planplaytogether.chat.service;

import com.planplaytogether.chat.ChatMessagePostedEvent;
import com.planplaytogether.chat.domain.ChatMessageType;
import com.planplaytogether.chat.repository.ChatMessageRepository;
import com.planplaytogether.chat.repository.ChatMessageRow;
import com.planplaytogether.chat.repository.ChatReadStateRepository;
import com.planplaytogether.chat.repository.ClientMessageRef;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.pagination.InstantIdCursor;
import com.planplaytogether.common.validation.TextInput;
import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;
import org.springframework.transaction.interceptor.TransactionAspectSupport;

/**
 * Plan chat (contract §9/§10), shared by REST and STOMP. Members send TEXT (1–4000 characters, newlines allowed) or
 * IMAGE (a READY {@code CHAT_IMAGE} upload of the sender, optional caption). {@code clientMsgId} makes resends
 * idempotent: the same id returns the original message. New messages are broadcast after commit.
 * <p>Chat does not take the plan lock ({@code lockForContentChange}): messages carry no balance, and a message
 * racing its sender's removal is harmless.
 */
@Service
public class ChatService {

    static final int BODY_MAX = 4000;
    static final int DEFAULT_LIMIT = 50;
    static final int MAX_LIMIT = 100;

    private final ChatMessageRepository messages;
    private final ChatReadStateRepository readStates;
    private final ChatMessageViewAssembler views;
    private final ChatBroadcaster broadcaster;
    private final ChatRateLimiter limiter;
    private final PlanAccessGuard access;
    private final MediaLibrary media;
    private final UserAccounts users;
    private final ApplicationEventPublisher publisher;
    private final Clock clock;

    public ChatService(ChatMessageRepository messages, ChatReadStateRepository readStates,
            ChatMessageViewAssembler views, ChatBroadcaster broadcaster, ChatRateLimiter limiter,
            PlanAccessGuard access, MediaLibrary media, UserAccounts users, ApplicationEventPublisher publisher,
            Clock clock) {
        this.messages = messages;
        this.readStates = readStates;
        this.views = views;
        this.broadcaster = broadcaster;
        this.limiter = limiter;
        this.access = access;
        this.media = media;
        this.users = users;
        this.publisher = publisher;
        this.clock = clock;
    }

    @Transactional
    public ChatPostResult post(UUID planId, UUID userId, ChatMessageInput input) {
        access.requireActiveMember(planId, userId);
        if (input.clientMsgId() == null) {
            throw DomainException.invalidField("clientMsgId", "is required");
        }
        messages.lockClientMessage(userId, input.clientMsgId());
        var existing = messages.findByClientMsgId(userId, input.clientMsgId());
        if (existing.isPresent()) {
            return resent(planId, existing.get());
        }
        ChatMessageType type = typeOf(input.type());
        String body = TextInput.optional(input.body(), "body", BODY_MAX, true);
        if (type == ChatMessageType.TEXT) {
            if (input.mediaId() != null) {
                throw DomainException.invalidField("mediaId", "is only for IMAGE messages");
            }
            if (body == null) {
                throw DomainException.invalidField("body", "must not be blank");
            }
        } else if (input.mediaId() == null) {
            throw DomainException.invalidField("mediaId", "is required for IMAGE messages");
        }
        limiter.acquireMessage(userId);
        if (type == ChatMessageType.IMAGE) {
            media.attach(input.mediaId(), userId, MediaKind.CHAT_IMAGE, planId, "mediaId");
        }

        UUID id = UuidV7.generate();
        Instant now = clock.instant().truncatedTo(ChronoUnit.MICROS);
        if (!messages.insertMemberMessage(id, planId, userId, type, body, input.mediaId(), input.clientMsgId(), now)) {
            // Backstop only (the lock above serialises resends): undo our attach, answer with the first message.
            TransactionAspectSupport.currentTransactionStatus().setRollbackOnly();
            return resent(planId, messages.findByClientMsgId(userId, input.clientMsgId()).orElseThrow());
        }
        ChatMessageView view = views.one(id);
        broadcaster.messageAfterCommit(planId, view);
        publisher.publishEvent(new ChatMessagePostedEvent(planId, id, userId, type.name(), body));   // pushes
        return new ChatPostResult(view, true);
    }

    @Transactional(readOnly = true)
    public CursorPage<ChatMessageView> list(UUID planId, UUID userId, String cursor, Integer limit) {
        access.requireActiveMember(planId, userId);
        int size = limit == null ? DEFAULT_LIMIT : limit;
        if (size < 1 || size > MAX_LIMIT) {
            throw DomainException.invalidField("limit", "must be between 1 and " + MAX_LIMIT);
        }
        List<ChatMessageRow> rows;
        if (cursor == null || cursor.isBlank()) {
            rows = messages.findFirstPage(planId, size + 1);
        } else {
            InstantIdCursor after = InstantIdCursor.decode(cursor);
            rows = messages.findPageAfter(planId, after.at(), after.id(), size + 1);
        }
        String next = null;
        if (rows.size() > size) {
            rows = rows.subList(0, size);
            ChatMessageRow last = rows.getLast();
            next = new InstantIdCursor(last.createdAt(), last.id()).encode();
        }
        return new CursorPage<>(views.views(planId, rows), next);
    }

    /** Moves my read marker to {@code messageId} (never backwards). */
    @Transactional
    public void markRead(UUID planId, UUID userId, UUID messageId) {
        access.requireActiveMember(planId, userId);
        Instant createdAt = messages.findCreatedAt(planId, messageId)
                .orElseThrow(() -> new DomainException(ErrorCode.MESSAGE_NOT_FOUND,
                        "This message does not exist in the plan."));
        readStates.markRead(planId, userId, messageId, createdAt);
    }

    /** At most one TYPING signal per user, plan and interval; extra ones are dropped silently. */
    public void typing(UUID planId, UUID userId) {
        access.requireActiveMember(planId, userId);
        if (!limiter.allowTyping(userId, planId)) {
            return;
        }
        UserSummary actor = users.summariesOf(List.of(userId)).get(userId);
        broadcaster.activity(planId, new ActivitySignal("TYPING", null, actor));
    }

    /** The original message again (re-broadcast, clients dedupe by id); a clientMsgId is never reused across plans. */
    private ChatPostResult resent(UUID planId, ClientMessageRef original) {
        if (!original.planId().equals(planId)) {
            throw DomainException.invalidField("clientMsgId", "was already used for a message in another plan");
        }
        ChatMessageView view = views.one(original.messageId());
        broadcaster.message(planId, view);
        return new ChatPostResult(view, false);
    }

    private static ChatMessageType typeOf(String type) {
        if ("TEXT".equals(type)) {
            return ChatMessageType.TEXT;
        }
        if ("IMAGE".equals(type)) {
            return ChatMessageType.IMAGE;
        }
        throw DomainException.invalidField("type", "must be TEXT or IMAGE");
    }
}
