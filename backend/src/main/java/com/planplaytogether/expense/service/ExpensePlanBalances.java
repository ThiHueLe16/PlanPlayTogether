package com.planplaytogether.expense.service;

import com.planplaytogether.expense.domain.PairwiseBalances;
import com.planplaytogether.expense.repository.BalanceRepository;
import com.planplaytogether.plan.OpenBalance;
import com.planplaytogether.plan.PlanBalances;
import com.planplaytogether.plan.PlanDebt;
import java.util.Collection;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** The plan module's view of balances: plan list totals, leave/remove checks and the deletion preview. */
@Component
public class ExpensePlanBalances implements PlanBalances {

    private final PlanBalanceReader reader;
    private final BalanceRepository balances;

    public ExpensePlanBalances(PlanBalanceReader reader, BalanceRepository balances) {
        this.reader = reader;
        this.balances = balances;
    }

    @Override
    public Map<UUID, Long> netByPlan(UUID userId, Collection<UUID> planIds) {
        return balances.netByPlan(userId, planIds);
    }

    @Override
    public List<OpenBalance> openBalances(UUID planId, UUID userId) {
        PairwiseBalances pairwise = reader.balancesOf(planId);
        return pairwise.openPairsOf(userId).stream()
                .map(pair -> {
                    UUID other = pair.debtor().equals(userId) ? pair.creditor() : pair.debtor();
                    return new OpenBalance(other, pairwise.netBetween(userId, other));
                })
                .toList();
    }

    @Override
    public List<PlanDebt> openDebts(UUID planId) {
        return reader.balancesOf(planId).pairs().stream()
                .map(pair -> new PlanDebt(pair.debtor(), pair.creditor(), pair.amountMinor()))
                .toList();
    }
}
