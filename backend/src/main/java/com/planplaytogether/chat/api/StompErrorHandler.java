package com.planplaytogether.chat.api;

import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.ErrorResponse;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.NestedExceptionUtils;
import org.springframework.messaging.Message;
import org.springframework.messaging.simp.stomp.StompCommand;
import org.springframework.messaging.simp.stomp.StompHeaderAccessor;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.stereotype.Component;
import org.springframework.util.Assert;
import org.springframework.web.socket.messaging.StompSubProtocolErrorHandler;
import org.springframework.web.socket.messaging.StompSubProtocolHandler;
import tools.jackson.databind.json.JsonMapper;

/**
 * ERROR frames for frames the server refuses (bad/expired token, forbidden subscription): {@code message} header =
 * the error code (e.g. {@code TOKEN_EXPIRED}), body = the error envelope. STOMP closes the connection after an ERROR.
 */
@Component
public class StompErrorHandler extends StompSubProtocolErrorHandler {

    private static final Logger log = LoggerFactory.getLogger(StompErrorHandler.class);

    private final JsonMapper json;

    public StompErrorHandler(JsonMapper json) {
        this.json = json;
    }

    /**
     * Spring's own STOMP handler refuses some frames with an {@link IllegalStateException} before they reach our
     * interceptor (a frame before CONNECT: "Unknown session"; a second CONNECT: "Session already exists"). Those are
     * client errors, not server failures.
     */
    private static boolean isProtocolRefusal(Throwable ex) {
        Throwable cause = NestedExceptionUtils.getMostSpecificCause(ex);
        if (!(cause instanceof IllegalStateException)) {
            return false;
        }
        for (StackTraceElement frame : cause.getStackTrace()) {
            if (!frame.getClassName().equals(Assert.class.getName())) {   // skip Assert.state(...)
                return frame.getClassName().startsWith(StompSubProtocolHandler.class.getName());
            }
        }
        return false;
    }

    @Override
    public Message<byte[]> handleClientMessageProcessingError(Message<byte[]> clientMessage, Throwable ex) {
        ErrorResponse envelope = StompErrors.envelope(ex);
        if ("INTERNAL_ERROR".equals(envelope.code()) && isProtocolRefusal(ex)) {
            envelope = new ErrorResponse(ErrorCode.FORBIDDEN.name(), "This frame is not allowed here.", null,
                    envelope.traceId());
        }
        if ("INTERNAL_ERROR".equals(envelope.code())) {
            // Only the root cause: the wrapping MessageDeliveryException prints the frame (headers, body).
            Throwable cause = NestedExceptionUtils.getMostSpecificCause(ex);
            log.warn("STOMP frame failed: {}: {}", cause.getClass().getName(), cause.getMessage());
        }
        StompHeaderAccessor headers = StompHeaderAccessor.create(StompCommand.ERROR);
        headers.setMessage(envelope.code());
        headers.setLeaveMutable(true);
        if (clientMessage != null) {
            StompHeaderAccessor client = StompHeaderAccessor.wrap(clientMessage);
            if (client.getReceipt() != null) {
                headers.setReceiptId(client.getReceipt());
            }
        }
        return MessageBuilder.createMessage(json.writeValueAsBytes(envelope), headers.getMessageHeaders());
    }
}
