package com.planplaytogether.user.service;

import com.planplaytogether.media.MediaKind;
import com.planplaytogether.media.MediaLibrary;
import com.planplaytogether.common.error.ConstraintViolations;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.validation.TextInput;
import com.planplaytogether.user.UserProfile;
import com.planplaytogether.user.domain.User;
import com.planplaytogether.user.repository.UserRepository;
import java.time.Clock;
import java.time.Instant;
import java.util.List;
import java.util.Map;
import java.util.Objects;
import java.util.Optional;
import java.util.UUID;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Editing the signed-in user's own profile ({@code PATCH /users/me}) and handle availability.
 * <ul>
 *   <li>handle and displayName can be changed but not cleared (they make the profile complete);</li>
 *   <li>bio and paymentNote are trimmed; blank or {@code null} clears them;</li>
 *   <li>text rules (code-point lengths, no control/format characters) come from {@link TextInput};</li>
 *   <li>avatarMediaId: a READY {@code AVATAR} upload of the user, or {@code null} to remove the avatar; the
 *       previous avatar file is deleted.</li>
 * </ul>
 * Handle uniqueness: a pre-check gives the normal answer; the unique index catches the race between two users
 * claiming the same handle at once, and both paths answer {@code 409 HANDLE_TAKEN}.
 */
@Service
public class UserProfileService {

    private static final String HANDLE_UNIQUE_CONSTRAINT = "users_handle_key";
    private static final int DISPLAY_NAME_MAX = 60;
    private static final int BIO_MAX = 280;
    private static final int PAYMENT_NOTE_MAX = 200;

    private final UserRepository users;
    private final HandleNormalizer handles;
    private final UserAccountService accounts;
    private final MediaLibrary media;
    private final Clock clock;

    public UserProfileService(UserRepository users, HandleNormalizer handles, UserAccountService accounts,
            MediaLibrary media, Clock clock) {
        this.users = users;
        this.handles = handles;
        this.accounts = accounts;
        this.media = media;
        this.clock = clock;
    }

    @Transactional
    public UserProfile update(UUID userId, ProfileChanges changes) {
        User user = users.findForUpdate(userId)
                .orElseThrow(() -> new DomainException(ErrorCode.USER_NOT_FOUND, "This user does not exist."));
        Instant now = clock.instant();

        if (changes.handle() != null) {
            String handle = handles.normalize(required(changes.handle(), "handle"));
            if (!handle.equals(user.getHandle())) {
                if (users.isHandleTakenByOther(handle, userId)) {
                    throw handleTaken(handle);
                }
                user.changeHandle(handle, now);
            }
        }
        if (changes.displayName() != null) {
            String displayName = TextInput.requiredLine(required(changes.displayName(), "displayName"),
                    "displayName", DISPLAY_NAME_MAX);
            if (!displayName.equals(user.getDisplayName())) {
                user.changeDisplayName(displayName, now);
            }
        }
        if (changes.bio() != null) {
            String bio = TextInput.optional(changes.bio().orElse(null), "bio", BIO_MAX, true);
            if (!Objects.equals(bio, user.getBio())) {
                user.changeBio(bio, now);
            }
        }
        if (changes.paymentNote() != null) {
            String paymentNote = TextInput.optional(changes.paymentNote().orElse(null), "paymentNote",
                    PAYMENT_NOTE_MAX, true);
            if (!Objects.equals(paymentNote, user.getPaymentNote())) {
                user.changePaymentNote(paymentNote, now);
            }
        }
        UUID replacedAvatar = null;
        if (changes.avatarMediaId() != null) {
            UUID avatar = changes.avatarMediaId().orElse(null);
            if (!Objects.equals(avatar, user.getAvatarMediaId())) {
                if (avatar != null) {
                    media.attach(avatar, userId, MediaKind.AVATAR, null, "avatarMediaId");
                }
                replacedAvatar = user.getAvatarMediaId();
                user.changeAvatar(avatar, now);
            }
        }

        try {
            users.flush();
        } catch (DataIntegrityViolationException ex) {
            if (ConstraintViolations.isViolationOf(ex, HANDLE_UNIQUE_CONSTRAINT)) {
                throw handleTaken(user.getHandle());
            }
            throw ex;
        }
        if (replacedAvatar != null) {
            media.release(List.of(replacedAvatar));   // after the flush: nothing references it any more
        }
        return accounts.profileOf(userId);
    }

    @Transactional(readOnly = true)
    public HandleAvailability availability(UUID userId, String rawHandle) {
        String handle = handles.normalize(rawHandle);
        return new HandleAvailability(handle, !users.isHandleTakenByOther(handle, userId));
    }

    private static String required(Optional<String> value, String field) {
        return value.orElseThrow(() -> DomainException.invalidField(field, "cannot be cleared"));
    }

    private static DomainException handleTaken(String handle) {
        return new DomainException(ErrorCode.HANDLE_TAKEN, "This handle is already taken.",
                Map.of("handle", handle));
    }
}
