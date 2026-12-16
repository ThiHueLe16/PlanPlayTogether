package com.planplaytogether.expense.api;

import com.planplaytogether.common.security.CurrentUser;
import com.planplaytogether.expense.api.dto.UpdateExpenseRequest;
import com.planplaytogether.expense.service.ExpenseDetailView;
import com.planplaytogether.expense.service.ExpenseService;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** One expense: read, replace, delete (contract §8). Membership is checked through the expense's plan. */
@RestController
@RequestMapping("/api/v1/expenses/{expenseId}")
public class ExpenseController {

    private final ExpenseService expenses;

    public ExpenseController(ExpenseService expenses) {
        this.expenses = expenses;
    }

    @GetMapping
    public ExpenseDetailView detail(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID expenseId) {
        return expenses.detail(expenseId, currentUser.id());
    }

    @PatchMapping
    public ExpenseDetailView update(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID expenseId,
            @Valid @RequestBody UpdateExpenseRequest request) {
        return expenses.update(expenseId, currentUser.id(), ExpenseRequests.toInput(request), request.version());
    }

    @DeleteMapping
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void delete(@AuthenticationPrincipal CurrentUser currentUser, @PathVariable UUID expenseId) {
        expenses.delete(expenseId, currentUser.id());
    }
}
