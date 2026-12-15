package com.planplaytogether.user.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import com.planplaytogether.user.ProvisionedUser;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserProfile;
import com.planplaytogether.user.repository.UserProfileRow;
import com.planplaytogether.user.repository.UserRepository;
import com.planplaytogether.user.UserSummary;
import java.util.Collection;
import java.util.HashMap;
import java.util.Map;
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

    private final UserRepository users;

    public UserAccountService(UserRepository users) {
        this.users = users;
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
                .map(UserAccountService::toProfile)
                .orElseThrow(() -> new DomainException(ErrorCode.USER_NOT_FOUND, "This user does not exist."));
    }

    @Override
    @Transactional(readOnly = true)
    public Map<UUID, UserSummary> summariesOf(Collection<UUID> userIds) {
        if (userIds.isEmpty()) {
            return Map.of();
        }
        Map<UUID, UserSummary> byId = new HashMap<>();
        users.findSummaries(Set.copyOf(userIds)).forEach(summary -> byId.put(summary.id(), summary));
        return byId;
    }

    private static UserProfile toProfile(UserProfileRow row) {
        boolean complete = row.handle() != null && row.displayName() != null;
        // avatarUrl (pre-signed GET URL) is filled in once the media module exists.
        return new UserProfile(row.id(), row.handle(), row.displayName(), null, row.bio(), row.paymentNote(),
                row.email(), row.phoneE164(), complete);
    }
}
