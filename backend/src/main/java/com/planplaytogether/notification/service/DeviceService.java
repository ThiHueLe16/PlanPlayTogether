package com.planplaytogether.notification.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.notification.domain.PushEnvironment;
import com.planplaytogether.notification.repository.PushDeviceRepository;
import java.time.Clock;
import java.util.Locale;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * {@code PUT /devices}, {@code POST /devices/unregister}: the app registers its push token while notifications are
 * allowed and removes it on sign-out or when they were turned off. A user keeps at most {@code max-devices-per-user}
 * (the newest).
 */
@Service
public class DeviceService {

    /** APNs tokens are hex bytes (32 today; up to 100 allowed). */
    private static final Pattern TOKEN = Pattern.compile("([0-9a-fA-F]{2}){16,100}");

    private final PushDeviceRepository devices;
    private final PushProperties properties;
    private final Clock clock;

    public DeviceService(PushDeviceRepository devices, PushProperties properties, Clock clock) {
        this.devices = devices;
        this.properties = properties;
        this.clock = clock;
    }

    @Transactional
    public void register(UUID userId, String token, PushEnvironment environment) {
        devices.register(normalized(token), userId, environment, clock.instant(), properties.maxDevicesPerUser());
    }

    @Transactional
    public void unregister(UUID userId, String token) {
        devices.unregister(normalized(token), userId);
    }

    private static String normalized(String token) {
        if (token == null || !TOKEN.matcher(token).matches()) {
            throw DomainException.invalidField("token", "must be the device's push token (hex)");
        }
        return token.toLowerCase(Locale.ROOT);
    }
}
