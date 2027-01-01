package com.planplaytogether.expense.service;

import com.planplaytogether.expense.repository.ExpenseRepository;
import com.planplaytogether.plan.GuestExpenseUsage;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** A guest in any non-deleted expense can't be removed (their share would vanish from the balances). */
@Component
public class ExpenseGuestUsage implements GuestExpenseUsage {

    private final ExpenseRepository expenses;

    public ExpenseGuestUsage(ExpenseRepository expenses) {
        this.expenses = expenses;
    }

    @Override
    public long expensesInvolving(UUID planId, UUID userId) {
        return expenses.countInvolving(planId, userId);
    }
}
