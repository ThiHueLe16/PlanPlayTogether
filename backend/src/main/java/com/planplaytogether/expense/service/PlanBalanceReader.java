package com.planplaytogether.expense.service;

import com.planplaytogether.expense.domain.PairwiseBalanceCalculator;
import com.planplaytogether.expense.domain.PairwiseBalances;
import com.planplaytogether.expense.repository.BalanceRepository;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** A plan's strict pairwise balances from two SQL aggregates (debts by pair, confirmed settlements by pair). */
@Component
public class PlanBalanceReader {

    private static final PairwiseBalanceCalculator CALCULATOR = new PairwiseBalanceCalculator();

    private final BalanceRepository balances;

    public PlanBalanceReader(BalanceRepository balances) {
        this.balances = balances;
    }

    public PairwiseBalances balancesOf(UUID planId) {
        return CALCULATOR.calculate(balances.debtEdges(planId), balances.confirmedPayments(planId));
    }
}
