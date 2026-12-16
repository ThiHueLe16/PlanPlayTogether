package com.planplaytogether.expense.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.expense.service.BalanceService;
import com.planplaytogether.expense.service.BalancesView;
import com.planplaytogether.expense.service.PairBalanceView;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** The plan's balances and the audit trail behind one pair (contract §8). */
@RestController
@RequestMapping("/api/v1/plans/{planId}/balances")
public class BalanceController {

    private final BalanceService balances;

    public BalanceController(BalanceService balances) {
        this.balances = balances;
    }

    @GetMapping
    public BalancesView balances(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId) {
        return balances.balances(planId, currentUser.id());
    }

    @GetMapping("/with/{userId}")
    public PairBalanceView pair(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @PathVariable UUID userId) {
        return balances.pair(planId, currentUser.id(), userId);
    }
}
