package com.planplaytogether.plan.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.plan.api.dto.TransferOwnershipRequest;
import com.planplaytogether.plan.service.MembershipService;
import com.planplaytogether.plan.service.PlanMemberView;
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
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Plan members: list, leave, remove, transfer ownership (contract §6). */
@RestController
@RequestMapping("/api/v1/plans/{planId}")
public class PlanMemberController {

    private final MembershipService memberships;

    public PlanMemberController(MembershipService memberships) {
        this.memberships = memberships;
    }

    @GetMapping("/members")
    public List<PlanMemberView> members(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @RequestParam(defaultValue = "false") boolean includeFormer) {
        return memberships.list(planId, currentUser.id(), includeFormer);
    }

    @PostMapping("/leave")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void leave(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        memberships.leave(planId, currentUser.id());
    }

    @DeleteMapping("/members/{userId}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void remove(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @PathVariable UUID userId) {
        memberships.remove(planId, currentUser.id(), userId);
    }

    @PostMapping("/transfer-ownership")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void transferOwnership(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody TransferOwnershipRequest request) {
        memberships.transferOwnership(planId, currentUser.id(), request.newOwnerId());
    }
}
