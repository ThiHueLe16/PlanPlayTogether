package com.planplaytogether.expense.domain;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.Combinators;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;

class PairwiseBalancePropertiesTest {

    private static final List<UUID> PEOPLE = List.of(TestUsers.A, TestUsers.B, TestUsers.C, TestUsers.D,
            TestUsers.HIGH);

    private final PairwiseBalanceCalculator calculator = new PairwiseBalanceCalculator();

    @Provide
    Arbitrary<List<DebtEdge>> debts() {
        return Combinators.combine(Arbitraries.of(PEOPLE), Arbitraries.of(PEOPLE),
                        Arbitraries.longs().between(0, 1_000_000))
                .filter((from, to, amount) -> !from.equals(to))
                .as(DebtEdge::new)
                .list().ofMaxSize(40);
    }

    @Provide
    Arbitrary<List<ConfirmedPayment>> payments() {
        return Combinators.combine(Arbitraries.of(PEOPLE), Arbitraries.of(PEOPLE),
                        Arbitraries.longs().between(0, 1_000_000))
                .filter((from, to, amount) -> !from.equals(to))
                .as(ConfirmedPayment::new)
                .list().ofMaxSize(10);
    }

    @Property
    void everyonesNetsAddUpToZero(@ForAll("debts") List<DebtEdge> debts,
                                  @ForAll("payments") List<ConfirmedPayment> payments) {
        PairwiseBalances balances = calculator.calculate(debts, payments);

        long sum = PEOPLE.stream().mapToLong(p -> balances.viewFor(p, PEOPLE).netMinor()).sum();
        assertThat(sum).isZero();
    }

    @Property
    void aPairDependsOnlyOnThatPairsOwnDebtsAndPayments(@ForAll("debts") List<DebtEdge> debts,
                                                        @ForAll("payments") List<ConfirmedPayment> payments) {
        PairwiseBalances balances = calculator.calculate(debts, payments);

        for (UUID x : PEOPLE) {
            for (UUID y : PEOPLE) {
                if (x.equals(y)) {
                    continue;
                }
                long expected = 0;   // what y owes x, from x's view
                for (DebtEdge d : debts) {
                    if (d.debtor().equals(y) && d.creditor().equals(x)) expected += d.amountMinor();
                    if (d.debtor().equals(x) && d.creditor().equals(y)) expected -= d.amountMinor();
                }
                for (ConfirmedPayment p : payments) {
                    if (p.from().equals(y) && p.to().equals(x)) expected -= p.amountMinor();
                    if (p.from().equals(x) && p.to().equals(y)) expected += p.amountMinor();
                }
                assertThat(balances.netBetween(x, y)).isEqualTo(expected);
                assertThat(balances.netBetween(y, x)).isEqualTo(-expected);
            }
        }
    }

    @Property
    void viewNetEqualsSumOfMemberNetsAndPairsAreUnique(@ForAll("debts") List<DebtEdge> debts,
                                                       @ForAll("payments") List<ConfirmedPayment> payments) {
        PairwiseBalances balances = calculator.calculate(debts, payments);

        for (UUID me : PEOPLE) {
            MemberBalanceView view = balances.viewFor(me, PEOPLE);
            assertThat(view.members().stream().mapToLong(MemberNet::netMinor).sum()).isEqualTo(view.netMinor());
            assertThat(view.members()).hasSize(PEOPLE.size() - 1);
        }
        List<String> pairKeys = new ArrayList<>();
        for (PairBalance pair : balances.pairs()) {
            assertThat(pair.amountMinor()).isPositive();
            String a = pair.debtor().toString();
            String b = pair.creditor().toString();
            pairKeys.add(a.compareTo(b) < 0 ? a + b : b + a);
        }
        assertThat(pairKeys).doesNotHaveDuplicates();
    }
}
