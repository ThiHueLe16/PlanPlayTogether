package com.planplaytogether.user.service;

import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.media.MediaUrls;
import com.planplaytogether.user.repository.UserSummaryRow;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import com.planplaytogether.common.validation.TextInput;
import com.planplaytogether.user.ProvisionedUser;
import com.planplaytogether.user.PublicProfile;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserProfile;
import com.planplaytogether.user.repository.UserProfileRow;
import com.planplaytogether.user.repository.UserRepository;
import com.planplaytogether.user.UserSummary;
import java.util.Collection;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Creates accounts on first sign-in and reads profiles. Creation uses {@code INSERT … ON CONFLICT DO NOTHING} so two
 * simultaneous first sign-ins with the same identifier end up with one account instead of a unique-index error.
 */
@Service
public class UserAccountService implements UserAccounts {

    /** Same limit as a profile's display name. */
    private static final int GUEST_NAME_MAX = 60;

    private final UserRepository users;
    private final MediaLibrary media;

    public UserAccountService(UserRepository users, MediaLibrary media) {
        this.users = users;
        this.media = media;
    }

    @Override
    @Transactional
    public ProvisionedUser provisionByEmail(String normalizedEmail) {
        boolean created = users.insertWithEmailIfAbsent(UuidV7.generate(), normalizedEmail) == 1;
        UUID id = users.findIdByEmail(normalizedEmail)
                .orElseThrow(() -> new IllegalStateException("user row missing right after insert"));
        return new ProvisionedUser(profileOf(id), created);
    }

    @Override
    @Transactional
    public ProvisionedUser provisionByPhone(String phoneE164) {
        boolean created = users.insertWithPhoneIfAbsent(UuidV7.generate(), phoneE164) == 1;
        UUID id = users.findIdByPhone(phoneE164)
                .orElseThrow(() -> new IllegalStateException("user row missing right after insert"));
        return new ProvisionedUser(profileOf(id), created);
    }

    @Override
    // noRollbackFor: a missing user must not mark a caller's surrounding transaction rollback-only.
    @Transactional(readOnly = true, noRollbackFor = DomainException.class)
    public UserProfile profileOf(UUID userId) {
        return users.findProfileRow(userId)
                .map(this::toProfile)
                .orElseThrow(() -> new DomainException(ErrorCode.USER_NOT_FOUND, "This user does not exist."));
    }

    @Override
    @Transactional(readOnly = true)
    public Optional<PublicProfile> publicProfileOf(UUID userId) {
        return users.findPublicProfileRow(userId).map(row -> {
            String avatarUrl = row.avatarMediaId() == null ? null
                    : avatarUrl(media.urlsOf(List.of(row.avatarMediaId())), row.avatarMediaId());
            return new PublicProfile(new UserSummary(row.id(), row.handle(), row.displayName(), avatarUrl, false,
                    UserSummaryRow.GUEST.equals(row.kind())),
                    row.paymentNote());
        });
    }

    @Override
    @Transactional
    public UUID createGuest(String displayName) {
        UUID id = UuidV7.generate();
        users.insertGuest(id, TextInput.requiredLine(displayName, "displayName", GUEST_NAME_MAX));
        return id;
    }

    @Override
    @Transactional
    public void renameGuest(UUID guestId, String displayName) {
        String name = TextInput.requiredLine(displayName, "displayName", GUEST_NAME_MAX);
        if (users.renameGuest(guestId, name) == 0) {
            throw new DomainException(ErrorCode.USER_NOT_FOUND, "This guest does not exist.");
        }
    }

    @Override
    @Transactional
    public void deleteOrphanGuests(Collection<UUID> guestIds) {
        if (!guestIds.isEmpty()) {
            users.deleteOrphanGuests(guestIds.toArray(UUID[]::new));
        }
    }

    @Override
    @Transactional(readOnly = true)
    public Map<UUID, UserSummary> summariesOf(Collection<UUID> userIds) {
        if (userIds.isEmpty()) {
            return Map.of();
        }
        List<UserSummaryRow> rows = users.findSummaries(Set.copyOf(userIds));
        Map<UUID, MediaUrls> avatars = media.urlsOf(
                rows.stream().map(UserSummaryRow::avatarMediaId).filter(Objects::nonNull).toList());
        Map<UUID, UserSummary> byId = new HashMap<>();
        for (UserSummaryRow row : rows) {
            byId.put(row.id(), new UserSummary(row.id(), row.handle(), row.displayName(),
                    avatarUrl(avatars, row.avatarMediaId()), false, row.isGuest()));
        }
        return byId;
    }

    private UserProfile toProfile(UserProfileRow row) {
        boolean complete = row.handle() != null && row.displayName() != null;
        String avatarUrl = row.avatarMediaId() == null ? null
                : avatarUrl(media.urlsOf(List.of(row.avatarMediaId())), row.avatarMediaId());
        return new UserProfile(row.id(), row.handle(), row.displayName(), avatarUrl, row.bio(), row.paymentNote(),
                row.email(), row.phoneE164(), complete);
    }

    private static String avatarUrl(Map<UUID, MediaUrls> urls, UUID mediaId) {
        MediaUrls avatar = mediaId == null ? null : urls.get(mediaId);
        return avatar == null ? null : avatar.url();
    }
}
