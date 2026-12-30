package com.planplaytogether.expense.service;

import com.planplaytogether.common.money.Money;
import com.planplaytogether.expense.domain.PairBalance;
import com.planplaytogether.expense.domain.PersonSpending;
import com.planplaytogether.expense.domain.PlanSpending;
import com.planplaytogether.expense.domain.SpendingCalculator;
import com.planplaytogether.expense.repository.SpendingRepository;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanAccessGuard;
import com.planplaytogether.plan.PlanMembershipQuery;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserSummary;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import java.util.function.Function;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Isolation;
import org.springframework.transaction.annotation.Transactional;

/**
 * "Who paid what" (contract §8): the plan's total spending and each person's part, what they paid so far and what is
 * still open between people. Read-only; balances come from {@link PlanBalanceReader}, never re-computed here.
 */
@Service
public class PlanSpendingService {

    private static final SpendingCalculator CALCULATOR = new SpendingCalculator();

    private final PlanAccessGuard access;
    private final PlanMembershipQuery memberships;
    private final PlanBalanceReader balances;
    private final SpendingRepository spending;
    private final UserAccounts users;

    public PlanSpendingService(PlanAccessGuard access, PlanMembershipQuery memberships, PlanBalanceReader balances,
            SpendingRepository spending, UserAccounts users) {
        this.access = access;
        this.memberships = memberships;
        this.balances = balances;
        this.spending = spending;
        this.users = users;
    }

    /** REPEATABLE READ: the sums and the balances come from one snapshot, so each person's numbers add up. */
    @Transactional(readOnly = true, isolation = Isolation.REPEATABLE_READ)
    public PlanSpendingView spending(UUID planId, UUID me) {
        PlanAccess plan = access.requireActiveMember(planId, me);
        String currency = plan.currency();
        PlanSpending result = CALCULATOR.calculate(spending.totalsOf(planId), balances.balancesOf(planId),
                memberships.activeMemberIds(planId));

        Set<UUID> people = new HashSet<>();
        result.people().forEach(person -> people.add(person.userId()));
        Map<UUID, UserSummary> summaries = users.summariesOf(people);
        Set<UUID> former = memberships.formerMemberIds(planId);
        Function<UUID, UserSummary> summaryOf = id -> summaries.get(id).asFormerMember(former.contains(id));

        List<PersonSpendingView> members = result.people().stream()
                .map(person -> view(person, currency, summaryOf))
                .toList();
        return new PlanSpendingView(currency, Money.of(result.totalMinor(), currency), members);
    }

    private static PersonSpendingView view(PersonSpending person, String currency,
            Function<UUID, UserSummary> summaryOf) {
        return new PersonSpendingView(summaryOf.apply(person.userId()),
                Money.of(person.shareMinor(), currency),
                Money.of(person.paidForExpensesMinor(), currency),
                Money.of(person.paymentsSentMinor(), currency),
                Money.of(person.paymentsReceivedMinor(), currency),
                Money.of(person.paidSoFarMinor(), currency),
                Money.of(person.stillToPayMinor(), currency),
                Money.of(person.toGetBackMinor(), currency),
                debts(person.owes(), PairBalance::creditor, currency, summaryOf),
                debts(person.owedBy(), PairBalance::debtor, currency, summaryOf));
    }

    private static List<SpendingDebtView> debts(List<PairBalance> pairs, Function<PairBalance, UUID> other,
            String currency, Function<UUID, UserSummary> summaryOf) {
        return pairs.stream()
                .map(pair -> new SpendingDebtView(summaryOf.apply(other.apply(pair)),
                        Money.of(pair.amountMinor(), currency)))
                .toList();
    }
}
