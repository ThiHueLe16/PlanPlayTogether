package com.planplaytogether.plan.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.plan.api.dto.CreateInviteRequest;
import com.planplaytogether.plan.service.CreatedInviteView;
import com.planplaytogether.plan.service.InvitePreviewView;
import com.planplaytogether.plan.service.InviteService;
import com.planplaytogether.plan.service.InviteView;
import com.planplaytogether.plan.service.PlanDetailView;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Invites (contract §6): managed under a plan, previewed and accepted by token or join code. */
@RestController
@RequestMapping("/api/v1")
public class InviteController {

    private final InviteService invites;

    public InviteController(InviteService invites) {
        this.invites = invites;
    }

    @PostMapping("/plans/{planId}/invites")
    @ResponseStatus(HttpStatus.CREATED)
    public CreatedInviteView create(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody CreateInviteRequest request) {
        return invites.create(planId, currentUser.id(), request.expiresInHours(), request.maxUses());
    }

    @GetMapping("/plans/{planId}/invites")
    public List<InviteView> list(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return invites.listUsable(planId, currentUser.id());
    }

    @DeleteMapping("/plans/{planId}/invites/{inviteId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void revoke(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @PathVariable UUID inviteId) {
        invites.revoke(planId, currentUser.id(), inviteId);
    }

    @GetMapping("/invites/{tokenOrCode}")
    public InvitePreviewView preview(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable String tokenOrCode) {
        return invites.preview(currentUser.id(), tokenOrCode);
    }

    @PostMapping("/invites/{tokenOrCode}/accept")
    public PlanDetailView accept(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable String tokenOrCode) {
        return invites.accept(currentUser.id(), tokenOrCode);
    }
}
