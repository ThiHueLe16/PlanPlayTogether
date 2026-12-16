package com.planplaytogether.expense.service;

import com.planplaytogether.expense.domain.PairwiseBalances;
import com.planplaytogether.expense.repository.BalanceRepository;
import com.planplaytogether.expense.repository.SettlementRepository;
import com.planplaytogether.expense.repository.SettlementRow;
import com.planplaytogether.plan.OpenBalance;
import com.planplaytogether.plan.PlanBalances;
import com.planplaytogether.plan.PlanDebt;
import java.util.Collection;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.stereotype.Component;

/** The plan module's view of balances: plan list totals, leave/remove checks and the deletion preview. */
@Component
public class ExpensePlanBalances implements PlanBalances {

    private final PlanBalanceReader reader;
    private final BalanceRepository balances;
    private final SettlementRepository settlements;

    public ExpensePlanBalances(PlanBalanceReader reader, BalanceRepository balances, SettlementRepository settlements) {
        this.reader = reader;
        this.balances = balances;
        this.settlements = settlements;
    }

    @Override
    public Map<UUID, Long> netByPlan(UUID userId, Collection<UUID> planIds) {
        return balances.netByPlan(userId, planIds);
    }

    @Override
    public List<OpenBalance> openBalances(UUID planId, UUID userId) {
        PairwiseBalances pairwise = reader.balancesOf(planId);
        Map<UUID, UUID> pendingByOther = new LinkedHashMap<>();
        for (SettlementRow row : settlements.findPendingOf(planId, userId)) {
            pendingByOther.put(row.fromUser().equals(userId) ? row.toUser() : row.fromUser(), row.id());
        }
        Map<UUID, OpenBalance> open = new LinkedHashMap<>();
        pairwise.openPairsOf(userId).forEach(pair -> {
            UUID other = pair.debtor().equals(userId) ? pair.creditor() : pair.debtor();
            open.put(other, new OpenBalance(other, pairwise.netBetween(userId, other), pendingByOther.get(other)));
        });
        pendingByOther.forEach((other, settlementId) -> open.computeIfAbsent(other,
                o -> new OpenBalance(o, pairwise.netBetween(userId, o), settlementId)));
        return List.copyOf(open.values());
    }

    @Override
    public List<PlanDebt> openDebts(UUID planId) {
        return reader.balancesOf(planId).pairs().stream()
                .map(pair -> new PlanDebt(pair.debtor(), pair.creditor(), pair.amountMinor()))
                .toList();
    }
}
