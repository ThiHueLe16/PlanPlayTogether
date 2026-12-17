package com.planplaytogether.plan.api;

import com.planplaytogether.common.idempotency.Idempotent;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.plan.api.dto.CreatePlanRequest;
import com.planplaytogether.plan.api.dto.UpdatePlanRequest;
import com.planplaytogether.plan.service.NewPlan;
import com.planplaytogether.plan.service.PlanChanges;
import com.planplaytogether.plan.service.PlanDetailView;
import com.planplaytogether.plan.service.PlanService;
import com.planplaytogether.plan.service.PlanSummaryView;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Plans (contract §6). Deletion and restore follow in the next step. */
@RestController
@RequestMapping("/api/v1/plans")
public class PlanController {

    private final PlanService plans;

    public PlanController(PlanService plans) {
        this.plans = plans;
    }

    @GetMapping
    public CursorPage<PlanSummaryView> myPlans(@AuthenticationPrincipal CurrentUser currentUser,
            @RequestParam(required = false) String cursor,
            @RequestParam(defaultValue = "30") @Min(1) @Max(100) int limit) {
        return plans.myPlans(currentUser.id(), cursor, limit);
    }

    @PostMapping
    @Idempotent
    @ResponseStatus(HttpStatus.CREATED)
    public PlanDetailView create(@AuthenticationPrincipal CurrentUser currentUser,
            @Valid @RequestBody CreatePlanRequest request) {
        return plans.create(currentUser.id(), new NewPlan(request.title(), request.description(),
                request.destination(), request.startDate(), request.endDate(), request.currency(),
                request.coverMediaId()));
    }

    @GetMapping("/{planId}")
    public PlanDetailView detail(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return plans.detail(planId, currentUser.id());
    }

    @PatchMapping("/{planId}")
    public PlanDetailView update(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody UpdatePlanRequest request) {
        return plans.update(planId, currentUser.id(), new PlanChanges(request.title(), request.description(),
                request.destination(), request.startDate(), request.endDate(), request.currency(),
                request.coverMediaId(), request.version()));
    }
}
