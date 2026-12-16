package com.planplaytogether.expense.api;

import com.planplaytogether.common.idempotency.Idempotent;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.expense.api.dto.CreateSettlementRequest;
import com.planplaytogether.expense.domain.SettlementStatus;
import com.planplaytogether.expense.service.SettlementInput;
import com.planplaytogether.expense.service.SettlementService;
import com.planplaytogether.expense.service.SettlementView;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** A plan's settlements: recording one and the list (contract §8). */
@RestController
@RequestMapping("/api/v1/plans/{planId}/settlements")
public class PlanSettlementController {

    private final SettlementService settlements;

    public PlanSettlementController(SettlementService settlements) {
        this.settlements = settlements;
    }

    @PostMapping
    @Idempotent
    @ResponseStatus(HttpStatus.CREATED)
    public SettlementView create(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody CreateSettlementRequest request) {
        return settlements.create(planId, currentUser.id(), new SettlementInput(request.toUserId(),
                request.amount().amountMinor(), request.amount().currency(), request.proofMediaId(), request.note()));
    }

    @GetMapping
    public CursorPage<SettlementView> list(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable UUID planId, @RequestParam(required = false) SettlementStatus status,
            @RequestParam(required = false) String cursor, @RequestParam(required = false) Integer limit) {
        return settlements.list(planId, currentUser.id(), status, cursor, limit);
    }
}
