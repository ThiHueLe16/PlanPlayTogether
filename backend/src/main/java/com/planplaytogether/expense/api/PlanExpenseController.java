package com.planplaytogether.expense.api;

import com.planplaytogether.common.idempotency.Idempotent;
import com.planplaytogether.common.pagination.CursorPage;
import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.expense.api.dto.CreateExpenseRequest;
import com.planplaytogether.expense.service.ExpenseDetailView;
import com.planplaytogether.expense.service.ExpenseService;
import com.planplaytogether.expense.service.ExpenseSummaryView;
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

/** A plan's expenses: the list and logging a new one (contract §8). */
@RestController
@RequestMapping("/api/v1/plans/{planId}/expenses")
public class PlanExpenseController {

    private final ExpenseService expenses;

    public PlanExpenseController(ExpenseService expenses) {
        this.expenses = expenses;
    }

    @GetMapping
    public CursorPage<ExpenseSummaryView> list(@AuthenticationPrincipal CurrentUser currentUser,
            @PathVariable UUID planId, @RequestParam(required = false) UUID eventId,
            @RequestParam(required = false) String cursor, @RequestParam(required = false) Integer limit) {
        return expenses.list(planId, currentUser.id(), eventId, cursor, limit);
    }

    @PostMapping
    @Idempotent
    @ResponseStatus(HttpStatus.CREATED)
    public ExpenseDetailView create(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID planId,
            @Valid @RequestBody CreateExpenseRequest request) {
        return expenses.create(planId, currentUser.id(), ExpenseRequests.toInput(request));
    }
}
