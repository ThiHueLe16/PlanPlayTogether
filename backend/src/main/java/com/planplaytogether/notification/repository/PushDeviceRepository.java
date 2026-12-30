package com.planplaytogether.notification.repository;

import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushEnvironment;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.Collection;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Repository;

/** {@code push_devices}: who gets pushes on which device. */
@Repository
public class PushDeviceRepository {

    private final NamedParameterJdbcTemplate jdbc;

    public PushDeviceRepository(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Registers the token for this user, then keeps their newest {@code keep}. Taken over from someone else (a new
     * sign-in on that device), the previous user's queued notifications for it are dropped: they were not for this
     * person.
     */
    public void register(String token, UUID userId, PushEnvironment environment, Instant now, int keep) {
        Map<String, Object> params = Map.of("token", token, "userId", userId, "environment", environment.name(),
                "now", Timestamp.from(now), "keep", keep);
        jdbc.update("""
                INSERT INTO push_devices (token, user_id, environment, registered_at)
                VALUES (:token, :userId, :environment, :now)
                ON CONFLICT (token) DO UPDATE
                    SET user_id = EXCLUDED.user_id, environment = EXCLUDED.environment,
                        registered_at = EXCLUDED.registered_at""", params);
        jdbc.update("DELETE FROM push_outbox WHERE token = :token AND user_id <> :userId", params);
        jdbc.update("""
                DELETE FROM push_devices WHERE user_id = :userId AND token NOT IN (
                    SELECT token FROM push_devices WHERE user_id = :userId
                    ORDER BY registered_at DESC, token LIMIT :keep)""", params);
    }

    /** Removes the token if it is this user's; another user's token is left alone. */
    public void unregister(String token, UUID userId) {
        jdbc.update("DELETE FROM push_devices WHERE token = :token AND user_id = :userId",
                Map.of("token", token, "userId", userId));
    }

    /**
     * The provider says the token is invalid since {@code at}; a registration after that (the app got the same token
     * again) is kept. Its queued notifications go with it.
     */
    public void forget(String token, Instant at) {
        jdbc.update("DELETE FROM push_devices WHERE token = :token AND registered_at <= :at",
                Map.of("token", token, "at", Timestamp.from(at)));
    }

    /** Which of these users have at least one device. */
    public Set<UUID> withDevices(Collection<UUID> userIds) {
        Set<UUID> found = new HashSet<>();
        if (userIds.isEmpty()) {
            return found;
        }
        jdbc.query("SELECT DISTINCT user_id FROM push_devices WHERE user_id IN (:ids)", Map.of("ids", userIds),
                rs -> {
                    found.add(rs.getObject("user_id", UUID.class));
                });
        return found;
    }

    public Map<UUID, List<PushDevice>> devicesOf(Collection<UUID> userIds) {
        Map<UUID, List<PushDevice>> devices = new HashMap<>();
        if (userIds.isEmpty()) {
            return devices;
        }
        jdbc.query("SELECT user_id, token, environment FROM push_devices WHERE user_id IN (:ids)",
                Map.of("ids", userIds), rs -> {
                    devices.computeIfAbsent(rs.getObject("user_id", UUID.class), id -> new ArrayList<>())
                            .add(new PushDevice(rs.getString("token"),
                                    PushEnvironment.valueOf(rs.getString("environment"))));
                });
        return devices;
    }
}
