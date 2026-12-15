package com.planplaytogether.expense.domain;

import static com.planplaytogether.expense.domain.TestUsers.A;
import static com.planplaytogether.expense.domain.TestUsers.B;
import static com.planplaytogether.expense.domain.TestUsers.C;
import static com.planplaytogether.expense.domain.TestUsers.D;
import static org.assertj.core.api.Assertions.assertThat;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class PairwiseBalanceCalculatorTest {

    private final SplitCalculator splits = new SplitCalculator();
    private final PairwiseBalanceCalculator calculator = new PairwiseBalanceCalculator();

    /** Mirrors the SQL aggregate: every participant other than the payer owes the payer their share. */
    private List<DebtEdge> expense(UUID payer, long total, UUID... participants) {
        List<DebtEdge> edges = new ArrayList<>();
        for (SplitShare share : splits.split(total, SplitType.EQUAL,
                List.of(participants).stream().map(SplitParticipant::equal).toList())) {
            if (!share.userId().equals(payer)) {
                edges.add(new DebtEdge(share.userId(), payer, share.shareMinor()));
            }
        }
        return edges;
    }

    private static List<DebtEdge> all(List<List<DebtEdge>> expenses) {
        return expenses.stream().flatMap(List::stream).toList();
    }

    @Test
    void contractExampleNetsPairsWithoutRerouting() {
        // A paid €30 for A, B, C; B paid €12 for A, B.
        PairwiseBalances balances = calculator.calculate(
                all(List.of(expense(A, 3000, A, B, C), expense(B, 1200, A, B))), List.of());

        assertThat(balances.pairs()).containsExactly(
                new PairBalance(B, A, 400),     // B owes A €10, A owes B €6 → B owes A €4
                new PairBalance(C, A, 1000));   // C owes A €10 — NOT routed through B
        assertThat(balances.netBetween(A, C)).isEqualTo(1000);
        assertThat(balances.netBetween(B, C)).isZero();
    }

    @Test
    void memberWhoTookPartInNothingIsZeroWithEveryone() {
        // Plan A, B, C, D; dinner only A, B, C (A paid €45).
        PairwiseBalances balances = calculator.calculate(expense(A, 4500, A, B, C), List.of());

        assertThat(balances.netBetween(A, B)).isEqualTo(1500);
        assertThat(balances.netBetween(A, C)).isEqualTo(1500);
        for (UUID other : List.of(A, B, C)) {
            assertThat(balances.netBetween(D, other)).isZero();
        }
        assertThat(balances.hasOpenBalance(D)).isFalse();
        assertThat(balances.hasOpenBalance(B)).isTrue();
    }

    @Test
    void confirmedSettlementReducesOnlyTheMatchingPair() {
        PairwiseBalances balances = calculator.calculate(expense(A, 4500, A, B, C),
                List.of(new ConfirmedPayment(B, A, 1000)));

        assertThat(balances.netBetween(A, B)).isEqualTo(500);
        assertThat(balances.netBetween(A, C)).isEqualTo(1500);
        assertThat(balances.debtOf(B, A)).isEqualTo(500);
        assertThat(balances.debtOf(A, B)).isZero();
    }

    @Test
    void fullSettlementClosesThePairAndOverpaymentFlipsIt() {
        PairwiseBalances settled = calculator.calculate(expense(A, 4500, A, B, C),
                List.of(new ConfirmedPayment(B, A, 1500)));
        PairwiseBalances overpaid = calculator.calculate(expense(A, 4500, A, B, C),
                List.of(new ConfirmedPayment(B, A, 1600)));

        assertThat(settled.netBetween(A, B)).isZero();
        assertThat(settled.openPairsOf(B)).isEmpty();
        assertThat(overpaid.pairs()).contains(new PairBalance(A, B, 100));
    }

    @Test
    void payersOwnShareIsNeverADebtAndRepeatedEdgesAddUp() {
        PairwiseBalances balances = calculator.calculate(
                List.of(new DebtEdge(B, A, 300), new DebtEdge(B, A, 200), new DebtEdge(A, B, 0)), List.of());

        assertThat(balances.pairs()).containsExactly(new PairBalance(B, A, 500));
    }

    @Test
    void myViewListsEveryOtherMemberIncludingSettledOnes() {
        PairwiseBalances balances = calculator.calculate(
                all(List.of(expense(A, 3000, A, B, C), expense(B, 1200, A, B), expense(D, 900, A, D))),
                List.of());

        MemberBalanceView view = balances.viewFor(A, List.of(B, C, D, A, B));

        assertThat(view.members()).containsExactly(
                new MemberNet(B, 400),      // they owe me → green
                new MemberNet(C, 1000),     // they owe me → green
                new MemberNet(D, -450));    // I owe them → red
        assertThat(view.totalOwedToMeMinor()).isEqualTo(1400);
        assertThat(view.totalIOweMinor()).isEqualTo(450);
        assertThat(view.netMinor()).isEqualTo(950);
    }

    @Test
    void settledMembersStillAppearAtZero() {
        PairwiseBalances balances = calculator.calculate(expense(A, 1000, A, B),
                List.of(new ConfirmedPayment(B, A, 500)));

        MemberBalanceView view = balances.viewFor(A, List.of(B, C));

        assertThat(view.members()).containsExactly(new MemberNet(B, 0), new MemberNet(C, 0));
        assertThat(view.netMinor()).isZero();
    }

    @Test
    void emptyPlanHasNoPairs() {
        PairwiseBalances balances = calculator.calculate(List.of(), List.of());

        assertThat(balances.pairs()).isEmpty();
        assertThat(balances.viewFor(A, List.of(B)).members()).containsExactly(new MemberNet(B, 0));
    }
}
