package com.planplaytogether.chat.api;

import com.planplaytogether.chat.api.dto.MarkReadRequest;
import com.planplaytogether.chat.api.dto.PostMessageRequest;
import com.planplaytogether.chat.service.ChatMessageInput;
import com.planplaytogether.chat.service.ChatMessageView;
import com.planplaytogether.chat.service.ChatPostResult;
import com.planplaytogether.chat.service.ChatService;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.security.CurrentUser;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Plan chat over REST (contract §9): history, the send fallback when the socket is down, read markers. */
@RestController
@RequestMapping("/api/v1/plans/{planId}/messages")
public class ChatController {

    private final ChatService chat;

    public ChatController(ChatService chat) {
        this.chat = chat;
    }

    @GetMapping
    public CursorPage<ChatMessageView> list(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable UUID planId, @RequestParam(required = false) String cursor,
            @RequestParam(required = false) Integer limit) {
        return chat.list(planId, currentUser.id(), cursor, limit);
    }

    /** {@code 201} for a new message, {@code 200} with the original for a resent {@code clientMsgId}. */
    @PostMapping
    public ResponseEntity<ChatMessageView> post(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable UUID planId, @Valid @RequestBody PostMessageRequest request) {
        ChatPostResult result = chat.post(planId, currentUser.id(),
                new ChatMessageInput(request.clientMsgId(), request.type(), request.body(), request.mediaId()));
        return ResponseEntity.status(result.created() ? HttpStatus.CREATED : HttpStatus.OK).body(result.message());
    }

    @PostMapping("/read")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void markRead(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody MarkReadRequest request) {
        chat.markRead(planId, currentUser.id(), request.lastReadMessageId());
    }
}
