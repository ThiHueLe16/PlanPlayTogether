package com.planplaytogether.expense.domain;

import static com.planplaytogether.expense.domain.TestUsers.A;
import static com.planplaytogether.expense.domain.TestUsers.B;
import static com.planplaytogether.expense.domain.TestUsers.C;
import static com.planplaytogether.expense.domain.TestUsers.D;
import static com.planplaytogether.expense.domain.TestUsers.HIGH;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.ArrayList;
import java.util.HashMap;
import java.util.List;
import java.util.Map;
import java.util.Random;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class SpendingCalculatorTest {

    private final SplitCalculator splits = new SplitCalculator();
    private final PairwiseBalanceCalculator balances = new PairwiseBalanceCalculator();
    private final SpendingCalculator calculator = new SpendingCalculator();

    /**
     * A small in-memory plan that mirrors both SQL aggregates: the balance edges ({@code BalanceRepository}) and the
     * per-person sums ({@code SpendingRepository}), so the test feeds the calculator what production feeds it.
     */
    private final class Ledger {
        final List<DebtEdge> edges = new ArrayList<>();
        final List<ConfirmedPayment> payments = new ArrayList<>();
        final Map<UUID, long[]> sums = new HashMap<>();   // share, paid, sent, received

        Ledger expense(UUID payer, long total, SplitType type, List<SplitParticipant> participants) {
            sum(payer)[1] += total;
            for (SplitShare share : splits.split(total, type, participants)) {
                sum(share.userId())[0] += share.shareMinor();
                if (!share.userId().equals(payer) && share.shareMinor() > 0) {
                    edges.add(new DebtEdge(share.userId(), payer, share.shareMinor()));
                }
            }
            return this;
        }

        Ledger equal(UUID payer, long total, UUID... participants) {
            return expense(payer, total, SplitType.EQUAL,
                    List.of(participants).stream().map(SplitParticipant::equal).toList());
        }

        Ledger settled(UUID from, UUID to, long amount) {
            payments.add(new ConfirmedPayment(from, to, amount));
            sum(from)[2] += amount;
            sum(to)[3] += amount;
            return this;
        }

        PlanSpending spending(UUID... members) {
            List<PersonTotals> totals = sums.entrySet().stream()
                    .map(e -> new PersonTotals(e.getKey(), e.getValue()[0], e.getValue()[1], e.getValue()[2],
                            e.getValue()[3]))
                    .toList();
            return calculator.calculate(totals, balances.calculate(edges, payments), List.of(members));
        }

        private long[] sum(UUID person) {
            return sums.computeIfAbsent(person, id -> new long[4]);
        }
    }

    private static PersonSpending of(PlanSpending spending, UUID person) {
        return spending.people().stream().filter(p -> p.userId().equals(person)).findFirst().orElseThrow();
    }

    private static void assertAddsUp(PersonSpending person) {
        assertThat(person.paidSoFarMinor())
                .isEqualTo(person.paidForExpensesMinor() + person.paymentsSentMinor() - person.paymentsReceivedMinor());
        assertThat(person.shareMinor())
                .as("share = paid so far + still to pay − to get back, for %s", person.userId())
                .isEqualTo(person.paidSoFarMinor() + person.stillToPayMinor() - person.toGetBackMinor());
    }

    @Test
    void totalIsWhatWasPaidAndEachPersonAddsUp() {
        // A paid €30 for A, B, C; B paid €12 for A, B.
        PlanSpending spending = new Ledger().equal(A, 3000, A, B, C).equal(B, 1200, A, B).spending(A, B, C);

        assertThat(spending.totalMinor()).isEqualTo(4200);
        PersonSpending a = of(spending, A);
        assertThat(a.shareMinor()).isEqualTo(1000 + 600);
        assertThat(a.paidForExpensesMinor()).isEqualTo(3000);
        assertThat(a.stillToPayMinor()).isZero();
        assertThat(a.toGetBackMinor()).isEqualTo(400 + 1000);   // B owes A €4 (netted), C owes A €10
        assertThat(a.owedBy()).containsExactly(new PairBalance(B, A, 400), new PairBalance(C, A, 1000));
        PersonSpending c = of(spending, C);
        assertThat(c.shareMinor()).isEqualTo(1000);
        assertThat(c.paidSoFarMinor()).isZero();
        assertThat(c.owes()).containsExactly(new PairBalance(C, A, 1000));   // never re-routed through B
        spending.people().forEach(SpendingCalculatorTest::assertAddsUp);
    }

    @Test
    void confirmedPaymentsCountAsPaidAndReduceWhatIsLeft() {
        // B owes A €5, then pays €2 back (confirmed).
        PlanSpending spending = new Ledger().equal(A, 1000, A, B).settled(B, A, 200).spending(A, B);

        assertThat(spending.totalMinor()).as("a payment between friends is not spending").isEqualTo(1000);
        PersonSpending b = of(spending, B);
        assertThat(b.shareMinor()).isEqualTo(500);
        assertThat(b.paymentsSentMinor()).isEqualTo(200);
        assertThat(b.paidSoFarMinor()).isEqualTo(200);
        assertThat(b.stillToPayMinor()).isEqualTo(300);
        PersonSpending a = of(spending, A);
        assertThat(a.paymentsReceivedMinor()).isEqualTo(200);
        assertThat(a.paidSoFarMinor()).isEqualTo(800);
        assertThat(a.toGetBackMinor()).isEqualTo(300);
        assertAddsUp(a);
        assertAddsUp(b);
    }

    @Test
    void remainderCentsStayInTheShares() {
        // €10.00 among three: 334, 333, 333 (EQUAL gives the remainder to the first by user id).
        PlanSpending spending = new Ledger().equal(B, 1000, A, B, C).spending(A, B, C);

        assertThat(spending.people().stream().mapToLong(PersonSpending::shareMinor).sum()).isEqualTo(1000);
        assertThat(of(spending, A).shareMinor()).isEqualTo(334);
        assertThat(of(spending, B).toGetBackMinor()).isEqualTo(334 + 333);
        spending.people().forEach(SpendingCalculatorTest::assertAddsUp);
    }

    @Test
    void zeroExponentCurrencyAmountsPassThroughUnchanged() {
        // A JPY plan (exponent 0): ¥1001 among two, minor units are whole yen.
        PlanSpending spending = new Ledger().equal(A, 1001, A, B).spending(A, B);

        assertThat(spending.totalMinor()).isEqualTo(1001);
        assertThat(of(spending, A).shareMinor() + of(spending, B).shareMinor()).isEqualTo(1001);
        spending.people().forEach(SpendingCalculatorTest::assertAddsUp);
    }

    @Test
    void membersWhoTookPartInNothingAreListedAtZero() {
        PlanSpending spending = new Ledger().equal(A, 900, A, B).spending(A, B, D);

        PersonSpending d = of(spending, D);
        assertThat(d.shareMinor()).isZero();
        assertThat(d.paidSoFarMinor()).isZero();
        assertThat(d.stillToPayMinor()).isZero();
        assertThat(d.toGetBackMinor()).isZero();
        assertThat(d.owes()).isEmpty();
        assertThat(d.owedBy()).isEmpty();
    }

    @Test
    void peopleOutsideTheMemberListStillAppear() {
        // C (a former member) shared an expense and is square; they still show with their part.
        PlanSpending spending = new Ledger().equal(A, 600, A, C).settled(C, A, 300).spending(A);

        assertThat(spending.people()).extracting(PersonSpending::userId).containsExactly(A, C);
        assertThat(of(spending, C).shareMinor()).isEqualTo(300);
        assertThat(of(spending, C).stillToPayMinor()).isZero();
    }

    @Test
    void peopleAreInCanonicalUserIdOrder() {
        PlanSpending spending = new Ledger().equal(HIGH, 600, HIGH, A).spending(HIGH, B, A);

        assertThat(spending.people()).extracting(PersonSpending::userId).containsExactly(A, B, HIGH);
    }

    @Test
    void emptyPlanHasZeroTotal() {
        PlanSpending spending = new Ledger().spending(A);

        assertThat(spending.totalMinor()).isZero();
        assertThat(spending.people()).extracting(PersonSpending::userId).containsExactly(A);
    }

    @Test
    void everyoneAddsUpOnRandomPlans() {
        Random random = new Random(20261230);
        List<UUID> people = List.of(A, B, C, D, HIGH);
        for (int round = 0; round < 300; round++) {
            Ledger ledger = new Ledger();
            int expenses = 1 + random.nextInt(8);
            for (int i = 0; i < expenses; i++) {
                List<UUID> participants = people.stream().filter(p -> random.nextBoolean()).toList();
                if (participants.isEmpty()) {
                    continue;
                }
                UUID payer = people.get(random.nextInt(people.size()));
                long total = 1 + random.nextInt(50_000);
                if (random.nextBoolean()) {
                    ledger.equal(payer, total, participants.toArray(UUID[]::new));
                } else {
                    ledger.expense(payer, total, SplitType.SHARES, participants.stream()
                            .map(p -> SplitParticipant.weighted(p, 1 + random.nextInt(4))).toList());
                }
            }
            PlanSpending before = ledger.spending(people.toArray(UUID[]::new));
            // Pay back part of some open debts (never more than is open, like the settlement rules).
            for (PersonSpending person : before.people()) {
                for (PairBalance debt : person.owes()) {
                    if (random.nextBoolean()) {
                        ledger.settled(debt.debtor(), debt.creditor(), 1 + random.nextInt((int) debt.amountMinor()));
                    }
                }
            }
            PlanSpending spending = ledger.spending(people.toArray(UUID[]::new));

            assertThat(spending.totalMinor())
                    .isEqualTo(spending.people().stream().mapToLong(PersonSpending::shareMinor).sum());
            assertThat(spending.people().stream().mapToLong(PersonSpending::stillToPayMinor).sum())
                    .isEqualTo(spending.people().stream().mapToLong(PersonSpending::toGetBackMinor).sum());
            spending.people().forEach(SpendingCalculatorTest::assertAddsUp);
            // Holds here because nothing is deleted after a payment (see the test below for when it doesn't).
            spending.people().forEach(person -> assertThat(person.paidSoFarMinor()).isNotNegative());
        }
    }

    @Test
    void anExpenseDeletedAfterBeingPaidBackLeavesThePayerOwingItBack() {
        // A paid €10 for A and B; B paid A €5 back (confirmed); then A deleted the expense.
        Ledger ledger = new Ledger();
        ledger.settled(B, A, 500);
        PlanSpending spending = ledger.spending(A, B);

        assertThat(spending.totalMinor()).isZero();
        PersonSpending a = of(spending, A);
        assertThat(a.paidSoFarMinor()).isEqualTo(-500);
        assertThat(a.stillToPayMinor()).isEqualTo(500);
        assertThat(a.owes()).containsExactly(new PairBalance(A, B, 500));
        PersonSpending b = of(spending, B);
        assertThat(b.paidSoFarMinor()).isEqualTo(500);
        assertThat(b.toGetBackMinor()).isEqualTo(500);
        assertAddsUp(a);
        assertAddsUp(b);
    }

    @Test
    void rejectsInvalidInput() {
        PairwiseBalances none = balances.calculate(List.of(), List.of());

        assertThatThrownBy(() -> calculator.calculate(
                List.of(PersonTotals.none(A), PersonTotals.none(A)), none, Set.of()))
                .isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PersonTotals(A, -1, 0, 0, 0)).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new PersonTotals(null, 0, 0, 0, 0)).isInstanceOf(NullPointerException.class);
        assertThatThrownBy(() -> calculator.calculate(null, none, Set.of())).isInstanceOf(NullPointerException.class);
    }
}
