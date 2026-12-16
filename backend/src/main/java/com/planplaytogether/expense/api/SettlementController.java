package com.planplaytogether.expense.api;

import com.planplaytogether.common.idempotency.Idempotent;
import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.expense.api.dto.RejectSettlementRequest;
import com.planplaytogether.expense.service.SettlementService;
import com.planplaytogether.expense.service.SettlementView;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Deciding a settlement: the creditor confirms or rejects, the debtor cancels (contract §8). */
@RestController
@RequestMapping("/api/v1/settlements/{settlementId}")
public class SettlementController {

    private final SettlementService settlements;

    public SettlementController(SettlementService settlements) {
        this.settlements = settlements;
    }

    @PostMapping("/confirm")
    @Idempotent
    public SettlementView confirm(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID settlementId) {
        return settlements.confirm(settlementId, currentUser.id());
    }

    @PostMapping("/reject")
    @Idempotent
    public SettlementView reject(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID settlementId,
            @Valid @RequestBody RejectSettlementRequest request) {
        return settlements.reject(settlementId, currentUser.id(), request.reason());
    }

    @PostMapping("/cancel")
    public SettlementView cancel(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID settlementId) {
        return settlements.cancel(settlementId, currentUser.id());
    }
}
