package com.planplaytogether.expense.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.domain.MemberBalanceView;
import com.planplaytogether.expense.domain.PairBalance;
import com.planplaytogether.expense.domain.PairwiseBalances;
import com.planplaytogether.expense.domain.UserIdOrder;
import com.planplaytogether.expense.repository.BalanceRepository;
import com.planplaytogether.expense.repository.PairItemRow;
import com.planplaytogether.expense.repository.PendingSettlementRow;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.HashMap;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * The Money tab (contract §8): strict pairwise balances from the stored, converted amounts only (never live rates),
 * reduced only by CONFIRMED settlements.
 */
@Service
public class BalanceService {

    private final PlanAccessGuard access;
    private final PlanMembershipQuery memberships;
    private final PlanBalanceReader reader;
    private final BalanceRepository balances;
    private final UserAccounts users;

    public BalanceService(PlanAccessGuard access, PlanMembershipQuery memberships, PlanBalanceReader reader,
            BalanceRepository balances, UserAccounts users) {
        this.access = access;
        this.memberships = memberships;
        this.reader = reader;
        this.balances = balances;
        this.users = users;
    }

    @Transactional(readOnly = true)
    public BalancesView balances(UUID planId, UUID me) {
        PlanAccess plan = access.requireActiveMember(planId, me);
        String currency = plan.currency();
        PairwiseBalances pairwise = reader.balancesOf(planId);
        List<UUID> others = memberships.activeMemberIds(planId).stream()
                .filter(id -> !id.equals(me))
                .sorted(UserIdOrder.CANONICAL)
                .toList();
        MemberBalanceView mine = pairwise.viewFor(me, others);

        Map<UUID, UUID> pendingWith = new HashMap<>();
        for (PendingSettlementRow pending : balances.pendingSettlementsOf(planId, me)) {
            pendingWith.put(pending.fromUser().equals(me) ? pending.toUser() : pending.fromUser(), pending.id());
        }
        Set<UUID> people = new HashSet<>(others);
        pairwise.pairs().forEach(pair -> {
            people.add(pair.debtor());
            people.add(pair.creditor());
        });
        Map<UUID, UserSummary> summaries = users.summariesOf(people);
        Set<UUID> former = memberships.formerMemberIds(planId);

        List<MemberBalanceItemView> members = mine.members().stream()
                .map(net -> new MemberBalanceItemView(summaryOf(summaries, former, net.userId()),
                        Money.of(net.netMinor(), currency), pendingWith.get(net.userId())))
                .toList();
        List<GroupPairView> groupPairs = pairwise.pairs().stream()
                .map(pair -> groupPair(pair, summaries, former, currency))
                .toList();
        return new BalancesView(currency, new MyBalanceView(Money.of(mine.netMinor(), currency),
                Money.of(mine.totalOwedToMeMinor(), currency), Money.of(mine.totalIOweMinor(), currency), members),
                groupPairs);
    }

    /** The audit trail with one person who is or was a member ({@code 404 USER_NOT_FOUND} otherwise). */
    @Transactional(readOnly = true)
    public PairBalanceView pair(UUID planId, UUID me, UUID other) {
        PlanAccess plan = access.requireActiveMember(planId, me);
        if (other.equals(me)) {
            throw DomainException.invalidField("userId", "must be someone else");
        }
        Set<UUID> former = memberships.formerMemberIds(planId);
        if (!former.contains(other) && !memberships.activeMemberIds(planId).contains(other)) {
            throw new DomainException(ErrorCode.USER_NOT_FOUND, "This person is not part of the plan.");
        }
        String currency = plan.currency();
        List<PairItemRow> rows = balances.pairItems(planId, me, other);
        long net = rows.stream().mapToLong(PairItemRow::effectMinor).reduce(0L, Math::addExact);
        List<PairItemView> items = rows.stream()
                .map(row -> new PairItemView(row.type(), row.id(), row.title(), row.at(),
                        Money.of(row.effectMinor(), currency)))
                .toList();
        return new PairBalanceView(summaryOf(users.summariesOf(List.of(other)), former, other),
                Money.of(net, currency), items);
    }

    private static GroupPairView groupPair(PairBalance pair, Map<UUID, UserSummary> summaries, Set<UUID> former,
            String currency) {
        return new GroupPairView(summaryOf(summaries, former, pair.debtor()),
                summaryOf(summaries, former, pair.creditor()), Money.of(pair.amountMinor(), currency));
    }

    /** Every id here has a users row (FKs from plan_members / expense_splits). */
    private static UserSummary summaryOf(Map<UUID, UserSummary> summaries, Set<UUID> former, UUID id) {
        return summaries.get(id).asFormerMember(former.contains(id));
    }
}
