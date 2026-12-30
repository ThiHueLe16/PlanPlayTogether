package com.planplaytogether.expense.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.expense.service.PlanSpendingService;
import com.planplaytogether.expense.service.PlanSpendingView;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RestController;

/** "Who paid what" in a plan (contract §8). */
@RestController
public class SpendingController {

    private final PlanSpendingService spending;

    public SpendingController(PlanSpendingService spending) {
        this.spending = spending;
    }

    @GetMapping("/api/v1/plans/{planId}/spending")
    public PlanSpendingView spending(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return spending.spending(planId, currentUser.id());
    }
}
