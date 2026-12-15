package com.planplaytogether.expense.service;

import com.planplaytogether.expense.repository.ExpenseRepository;
import com.planplaytogether.plan.PlanContentCounter;
import com.planplaytogether.plan.PlanContentKind;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** Non-deleted expenses, for the plan deletion preview. */
@Component
public class ExpenseContentCounter implements PlanContentCounter {

    private final ExpenseRepository expenses;

    public ExpenseContentCounter(ExpenseRepository expenses) {
        this.expenses = expenses;
    }

    @Override
    public Map<PlanContentKind, Long> countByKind(UUID planId) {
        return Map.of(PlanContentKind.EXPENSES, expenses.countActive(planId));
    }
}
