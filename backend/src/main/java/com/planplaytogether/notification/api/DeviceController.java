package com.planplaytogether.notification.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.notification.api.dto.RegisterDeviceRequest;
import com.planplaytogether.notification.api.dto.UnregisterDeviceRequest;
import com.planplaytogether.notification.service.DeviceService;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Push tokens of my devices (contract §12); tokens only ever in bodies. */
@RestController
@RequestMapping("/api/v1/devices")
public class DeviceController {

    private final DeviceService devices;

    public DeviceController(DeviceService devices) {
        this.devices = devices;
    }

    @PutMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void register(@AuthenticationPrincipal CurrentUser currentUser,
            @Valid @RequestBody RegisterDeviceRequest request) {
        devices.register(currentUser.id(), request.token(), request.environment());
    }

    @PostMapping("/unregister")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void unregister(@AuthenticationPrincipal CurrentUser currentUser,
            @Valid @RequestBody UnregisterDeviceRequest request) {
        devices.unregister(currentUser.id(), request.token());
    }
}
