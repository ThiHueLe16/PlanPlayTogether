package com.planplaytogether.notification.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.notification.api.dto.PlanNotificationSettingsRequest;
import com.planplaytogether.notification.api.dto.PlanNotificationSettingsResponse;
import com.planplaytogether.notification.service.PlanNotificationService;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Mute or unmute a plan's pushes (contract §12). */
@RestController
@RequestMapping("/api/v1/plans/{planId}/notifications")
public class PlanNotificationController {

    private final PlanNotificationService settings;

    public PlanNotificationController(PlanNotificationService settings) {
        this.settings = settings;
    }

    @GetMapping
    public PlanNotificationSettingsResponse get(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable UUID planId) {
        return new PlanNotificationSettingsResponse(settings.isMuted(planId, currentUser.id()));
    }

    @PutMapping
    public PlanNotificationSettingsResponse put(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable UUID planId, @Valid @RequestBody PlanNotificationSettingsRequest request) {
        return new PlanNotificationSettingsResponse(settings.setMuted(planId, currentUser.id(), request.muted()));
    }
}
