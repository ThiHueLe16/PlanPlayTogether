package com.planplaytogether.user.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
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
import org.hibernate.exception.ConstraintViolationException;
import org.postgresql.util.PSQLException;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Editing the signed-in user's own profile ({@code PATCH /users/me}) and handle availability.
 * <ul>
 *   <li>handle and displayName can be changed but not cleared (they make the profile complete);</li>
 *   <li>bio and paymentNote are trimmed; blank or {@code null} clears them;</li>
 *   <li>lengths count Unicode code points (as PostgreSQL VARCHAR(n) does); control/format characters are refused;</li>
 *   <li>avatarMediaId can only be cleared until the media module exists.</li>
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
    private final Clock clock;

    public UserProfileService(UserRepository users, HandleNormalizer handles, UserAccountService accounts,
            Clock clock) {
        this.users = users;
        this.handles = handles;
        this.accounts = accounts;
        this.clock = clock;
    }

    @Transactional
    public UserProfile update(UUID userId, ProfileChanges changes) {
        User user = users.findById(userId)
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
            String displayName = required(changes.displayName(), "displayName").strip();
            if (displayName.isEmpty() || codePoints(displayName) > DISPLAY_NAME_MAX) {
                throw invalid("displayName", "must be 1–60 characters");
            }
            rejectForbiddenCharacters(displayName, "displayName", false);
            if (!displayName.equals(user.getDisplayName())) {
                user.changeDisplayName(displayName, now);
            }
        }
        if (changes.bio() != null) {
            String bio = optionalText(changes.bio(), "bio", BIO_MAX);
            if (!Objects.equals(bio, user.getBio())) {
                user.changeBio(bio, now);
            }
        }
        if (changes.paymentNote() != null) {
            String paymentNote = optionalText(changes.paymentNote(), "paymentNote", PAYMENT_NOTE_MAX);
            if (!Objects.equals(paymentNote, user.getPaymentNote())) {
                user.changePaymentNote(paymentNote, now);
            }
        }
        if (changes.avatarMediaId() != null) {
            if (changes.avatarMediaId().isPresent()) {
                throw invalid("avatarMediaId", "avatar upload is not available yet");
            }
            if (user.getAvatarMediaId() != null) {
                user.clearAvatar(now);
            }
        }

        try {
            users.flush();
        } catch (DataIntegrityViolationException ex) {
            if (violates(ex, HANDLE_UNIQUE_CONSTRAINT)) {
                throw handleTaken(user.getHandle());
            }
            throw ex;
        }
        return accounts.profileOf(userId);
    }

    @Transactional(readOnly = true)
    public HandleAvailability availability(UUID userId, String rawHandle) {
        String handle = handles.normalize(rawHandle);
        return new HandleAvailability(handle, !users.isHandleTakenByOther(handle, userId));
    }

    private static String required(Optional<String> value, String field) {
        return value.orElseThrow(() -> invalid(field, "cannot be cleared"));
    }

    /** Trimmed text, {@code null} when cleared or blank; length counted in code points (like VARCHAR(n)). */
    private static String optionalText(Optional<String> value, String field, int maxCodePoints) {
        String text = value.map(String::strip).filter(stripped -> !stripped.isEmpty()).orElse(null);
        if (text == null) {
            return null;
        }
        if (codePoints(text) > maxCodePoints) {
            throw invalid(field, "must be at most " + maxCodePoints + " characters");
        }
        rejectForbiddenCharacters(text, field, true);
        return text;
    }

    /**
     * Control, format (zero-width, bidi overrides such as U+202E), surrogate and unassigned code points are refused:
     * PostgreSQL rejects NUL, and the others let one member disguise their name as another's.
     */
    private static void rejectForbiddenCharacters(String text, String field, boolean allowNewlines) {
        boolean forbidden = text.codePoints().anyMatch(cp -> {
            if (allowNewlines && cp == '\n') {
                return false;
            }
            int type = Character.getType(cp);
            return type == Character.CONTROL || type == Character.FORMAT
                    || type == Character.SURROGATE || type == Character.UNASSIGNED;
        });
        if (forbidden) {
            throw invalid(field, "contains invalid characters");
        }
    }

    private static int codePoints(String text) {
        return text.codePointCount(0, text.length());
    }

    /** Constraint name from Hibernate, else from PgJDBC's structured error (independent of server message language). */
    private static boolean violates(DataIntegrityViolationException ex, String constraint) {
        for (Throwable cause = ex; cause != null; cause = cause.getCause()) {
            if (cause instanceof ConstraintViolationException violation && violation.getConstraintName() != null) {
                return constraint.equals(violation.getConstraintName());
            }
            if (cause instanceof PSQLException psql && psql.getServerErrorMessage() != null) {
                return constraint.equals(psql.getServerErrorMessage().getConstraint());
            }
        }
        return false;
    }

    private static DomainException handleTaken(String handle) {
        return new DomainException(ErrorCode.HANDLE_TAKEN, "This handle is already taken.",
                Map.of("handle", handle));
    }

    private static DomainException invalid(String field, String message) {
        return new DomainException(ErrorCode.VALIDATION_FAILED, "Some fields are invalid.",
                Map.of("fieldErrors", List.of(new FieldErrorDetail(field, message))));
    }
}
