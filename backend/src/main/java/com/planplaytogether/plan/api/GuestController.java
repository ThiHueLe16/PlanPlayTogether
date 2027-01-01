package com.planplaytogether.plan.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.plan.api.dto.GuestNameRequest;
import com.planplaytogether.plan.service.GuestService;
import com.planplaytogether.plan.service.PlanMemberView;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Guests: people in a plan without an account yet — add, rename, remove (contract §6 "Guests"). */
@RestController
@RequestMapping("/api/v1/plans/{planId}/guests")
public class GuestController {

    private final GuestService guests;

    public GuestController(GuestService guests) {
        this.guests = guests;
    }

    @PostMapping
    @ResponseStatus(HttpStatus.CREATED)
    public PlanMemberView add(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody GuestNameRequest request) {
        return guests.add(planId, currentUser.id(), request.displayName());
    }

    @PatchMapping("/{guestId}")
    public PlanMemberView rename(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @PathVariable UUID guestId, @Valid @RequestBody GuestNameRequest request) {
        return guests.rename(planId, currentUser.id(), guestId, request.displayName());
    }

    @DeleteMapping("/{guestId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void remove(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @PathVariable UUID guestId) {
        guests.remove(planId, currentUser.id(), guestId);
    }
}
