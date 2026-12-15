package com.planplaytogether.plan.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.plan.api.dto.DeletePlanRequest;
import com.planplaytogether.plan.service.DeletedPlanView;
import com.planplaytogether.plan.service.DeletionPreviewView;
import com.planplaytogether.plan.service.PlanDeletionService;
import com.planplaytogether.plan.service.PlanDeletionView;
import com.planplaytogether.plan.service.PlanDetailView;
import jakarta.validation.Valid;
import java.util.List;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Plan deletion (contract §6): preview, soft delete, recently deleted, restore. */
@RestController
@RequestMapping("/api/v1/plans")
public class PlanDeletionController {

    private final PlanDeletionService deletions;

    public PlanDeletionController(PlanDeletionService deletions) {
        this.deletions = deletions;
    }

    @GetMapping("/{planId}/deletion-preview")
    public DeletionPreviewView preview(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return deletions.preview(planId, currentUser.id());
    }

    @DeleteMapping("/{planId}")
    public PlanDeletionView delete(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody DeletePlanRequest request) {
        return deletions.delete(planId, currentUser.id(), request.confirmTitle());
    }

    @GetMapping("/deleted")
    public List<DeletedPlanView> deleted(@AuthenticationPrincipal CurrentUser currentUser) {
        return deletions.deletedBy(currentUser.id());
    }

    @PostMapping("/{planId}/restore")
    public PlanDetailView restore(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return deletions.restore(planId, currentUser.id());
    }
}
