package com.planplaytogether.chat.api;

import com.planplaytogether.chat.api.dto.PostMessageRequest;
import com.planplaytogether.chat.service.ChatMessageInput;
import com.planplaytogether.chat.service.ChatService;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorResponse;
import jakarta.validation.Valid;
import java.security.Principal;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.NestedExceptionUtils;
import org.springframework.messaging.Message;
import org.springframework.messaging.handler.annotation.DestinationVariable;
import org.springframework.messaging.handler.annotation.MessageExceptionHandler;
import org.springframework.messaging.handler.annotation.MessageMapping;
import org.springframework.messaging.handler.annotation.Payload;
import org.springframework.messaging.simp.annotation.SendToUser;
import org.springframework.stereotype.Controller;
import tools.jackson.databind.JsonNode;
import tools.jackson.databind.json.JsonMapper;

/**
 * Plan chat over STOMP (contract §10). Sent messages are broadcast to {@code /topic/plans/{planId}/messages} by the
 * service after commit; a refused message comes back on the sender's {@code /user/queue/errors} with
 * {@code details.clientMsgId}, and the connection stays open.
 */
@Controller
public class ChatStompController {

    private static final Logger log = LoggerFactory.getLogger(ChatStompController.class);

    private final ChatService chat;
    private final JsonMapper json;

    public ChatStompController(ChatService chat, JsonMapper json) {
        this.chat = chat;
        this.json = json;
    }

    @MessageMapping("/plans/{planId}/messages")
    public void send(@DestinationVariable UUID planId, @Valid @Payload PostMessageRequest request,
            Principal principal) {
        try {
            chat.post(planId, userId(principal),
                    new ChatMessageInput(request.clientMsgId(), request.type(), request.body(), request.mediaId()));
        } catch (DomainException ex) {
            Map<String, Object> details = new HashMap<>(ex.details());
            details.put("clientMsgId", request.clientMsgId());
            throw new DomainException(ex.code(), ex.getMessage(), details);
        }
    }

    @MessageMapping("/plans/{planId}/typing")
    public void typing(@DestinationVariable UUID planId, Principal principal) {
        chat.typing(planId, userId(principal));
    }

    /** Every refused SEND → the sender's error queue, with the message's {@code clientMsgId} when it has one. */
    @MessageExceptionHandler
    @SendToUser(destinations = "/queue/errors", broadcast = false)
    public ErrorResponse onError(Throwable ex, Message<?> message) {
        ErrorResponse envelope = StompErrors.envelope(ex);
        if ("INTERNAL_ERROR".equals(envelope.code())) {
            Throwable cause = NestedExceptionUtils.getMostSpecificCause(ex);
            log.warn("STOMP message failed: {}: {}", cause.getClass().getName(), cause.getMessage());
        }
        if (envelope.details() != null && envelope.details().containsKey("clientMsgId")) {
            return envelope;
        }
        String clientMsgId = clientMsgIdOf(message);
        if (clientMsgId == null) {
            return envelope;
        }
        Map<String, Object> details = new HashMap<>(envelope.details() == null ? Map.of() : envelope.details());
        details.put("clientMsgId", clientMsgId);
        return new ErrorResponse(envelope.code(), envelope.message(), details, envelope.traceId());
    }

    private String clientMsgIdOf(Message<?> message) {
        if (!(message.getPayload() instanceof byte[] payload)) {
            return null;
        }
        try {
            JsonNode id = json.readTree(payload).get("clientMsgId");
            return id != null && id.isString() ? id.asString() : null;
        } catch (RuntimeException unreadable) {
            return null;
        }
    }

    private static UUID userId(Principal principal) {
        return ((StompPrincipal) principal).userId();
    }
}
