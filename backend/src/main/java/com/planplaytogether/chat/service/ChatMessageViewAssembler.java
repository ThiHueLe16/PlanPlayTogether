package com.planplaytogether.chat.service;

import com.planplaytogether.chat.repository.ChatMessageRepository;
import com.planplaytogether.chat.repository.ChatMessageRow;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Rows → {@link ChatMessageView}: one query each for senders, former members and image URLs per page. */
@Component
public class ChatMessageViewAssembler {

    private final ChatMessageRepository messages;
    private final UserAccounts users;
    private final PlanMembershipQuery memberships;
    private final MediaLibrary media;

    public ChatMessageViewAssembler(ChatMessageRepository messages, UserAccounts users,
            PlanMembershipQuery memberships, MediaLibrary media) {
        this.messages = messages;
        this.users = users;
        this.memberships = memberships;
        this.media = media;
    }

    public ChatMessageView one(UUID messageId) {
        ChatMessageRow row = messages.findRow(messageId).orElseThrow();
        return views(row.planId(), List.of(row)).getFirst();
    }

    public List<ChatMessageView> views(UUID planId, List<ChatMessageRow> rows) {
        if (rows.isEmpty()) {
            return List.of();
        }
        List<UUID> senderIds = rows.stream().map(ChatMessageRow::senderId).filter(Objects::nonNull).distinct().toList();
        Map<UUID, UserSummary> senders = senderIds.isEmpty() ? Map.of() : users.summariesOf(senderIds);
        Set<UUID> former = senderIds.isEmpty() ? Set.of() : memberships.formerMemberIds(planId);
        List<UUID> mediaIds = rows.stream().map(ChatMessageRow::mediaId).filter(Objects::nonNull).toList();
        Map<UUID, MediaUrls> urls = mediaIds.isEmpty() ? Map.of() : media.urlsOf(mediaIds);
        return rows.stream().map(row -> {
            UserSummary sender = row.senderId() == null ? null : senders.get(row.senderId());
            MediaUrls image = row.mediaId() == null ? null : urls.get(row.mediaId());
            return new ChatMessageView(row.id(), row.clientMsgId(), row.type().name(),
                    sender == null ? null : sender.asFormerMember(former.contains(row.senderId())), row.body(),
                    image == null ? null : image.url(),
                    row.refType() == null ? null : new ChatRefView(row.refType().name(), row.refId()),
                    row.createdAt());
        }).toList();
    }
}
