package com.planplaytogether.chat.api;

import com.planplaytogether.chat.domain.PlanSection;
import com.planplaytogether.chat.service.PlanSectionSeenService;
import com.planplaytogether.common.security.CurrentUser;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PutMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** {@code PUT /plans/{planId}/seen/{section}} (contract §6): clears the itinerary or expenses badge. */
@RestController
public class PlanSeenController {

    private final PlanSectionSeenService seen;

    public PlanSeenController(PlanSectionSeenService seen) {
        this.seen = seen;
    }

    @PutMapping("/api/v1/plans/{planId}/seen/{section}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void markSeen(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @PathVariable String section) {
        seen.markSeen(planId, currentUser.id(), PlanSection.fromPath(section));
    }
}
