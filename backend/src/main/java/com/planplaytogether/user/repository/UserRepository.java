package com.planplaytogether.user.repository;

import com.planplaytogether.user.domain.User;
import jakarta.persistence.LockModeType;
import java.util.Collection;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Lock;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;

/**
 * Users table. Email lookups cast the parameter to {@code citext} so they use the unique index on {@code email}
 * (comparing a citext column with a varchar parameter would fall back to text equality and skip the index).
 */
public interface UserRepository extends JpaRepository<User, UUID> {

    /** Profile edits lock the row: two concurrent avatar changes must not both attach and leak one upload. */
    @Lock(LockModeType.PESSIMISTIC_WRITE)
    @Query("select u from User u where u.id = :id")
    Optional<User> findForUpdate(UUID id);

    /** @return 1 if a new user was inserted, 0 if the email already exists (concurrent sign-ins are safe). */
    @Modifying
    @Query(value = "INSERT INTO users (id, email) VALUES (:id, CAST(:email AS citext)) ON CONFLICT (email) DO NOTHING",
            nativeQuery = true)
    int insertWithEmailIfAbsent(UUID id, String email);

    /** @return 1 if a new user was inserted, 0 if the phone number already exists. */
    @Modifying
    @Query(value = "INSERT INTO users (id, phone_e164) VALUES (:id, :phone) ON CONFLICT (phone_e164) DO NOTHING",
            nativeQuery = true)
    int insertWithPhoneIfAbsent(UUID id, String phone);

    @Query(value = "SELECT id FROM users WHERE email = CAST(:email AS citext)", nativeQuery = true)
    Optional<UUID> findIdByEmail(String email);

    @Query(value = "SELECT id FROM users WHERE phone_e164 = :phone", nativeQuery = true)
    Optional<UUID> findIdByPhone(String phone);

    /** Whether someone other than {@code userId} holds this handle (case-insensitive, uses the unique index). */
    @Query(value = "SELECT EXISTS (SELECT 1 FROM users WHERE handle = CAST(:handle AS citext) AND id <> :userId)",
            nativeQuery = true)
    boolean isHandleTakenByOther(String handle, UUID userId);

    @Query("""
            select new com.planplaytogether.user.repository.UserSummaryRow(
                u.id, u.handle, u.displayName, u.avatarMediaId, u.kind)
            from User u where u.id in :ids""")
    List<UserSummaryRow> findSummaries(Collection<UUID> ids);

    @Modifying
    @Query(value = "INSERT INTO users (id, kind, display_name) VALUES (:id, 'GUEST', :displayName)", nativeQuery = true)
    int insertGuest(UUID id, String displayName);

    @Modifying
    @Query(value = """
            DELETE FROM users u WHERE u.id = ANY (:ids) AND u.kind = 'GUEST'
              AND NOT EXISTS (SELECT 1 FROM plan_members m WHERE m.user_id = u.id)""", nativeQuery = true)
    int deleteOrphanGuests(UUID[] ids);

    /** @return 1 if renamed, 0 if there is no such guest. */
    @Modifying
    @Query(value = "UPDATE users SET display_name = :displayName, updated_at = now() WHERE id = :id AND kind = 'GUEST'",
            nativeQuery = true)
    int renameGuest(UUID id, String displayName);

    @Query("""
            select new com.planplaytogether.user.repository.UserProfileRow(
                u.id, u.handle, u.displayName, u.avatarMediaId, u.bio, u.paymentNote, u.email, u.phoneE164)
            from User u where u.id = :id""")
    Optional<UserProfileRow> findProfileRow(UUID id);

    @Query("""
            select new com.planplaytogether.user.repository.PublicProfileRow(
                u.id, u.handle, u.displayName, u.avatarMediaId, u.paymentNote, u.kind)
            from User u where u.id = :id""")
    Optional<PublicProfileRow> findPublicProfileRow(UUID id);
}
