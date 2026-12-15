package com.planplaytogether.expense.domain;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static com.planplaytogether.expense.domain.TestUsers.A;
import static com.planplaytogether.expense.domain.TestUsers.B;
import static com.planplaytogether.expense.domain.TestUsers.D;
import static org.assertj.core.api.Assertions.assertThatCode;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.Money;
import java.util.List;
import org.assertj.core.api.Assertions;
import org.junit.jupiter.api.Test;

class SettlementCreationPolicyTest {

    private final SettlementCreationPolicy policy = new SettlementCreationPolicy();
    // B owes A €14.50; D took part in nothing.
    private final PairwiseBalances balances = new PairwiseBalanceCalculator()
            .calculate(List.of(new DebtEdge(B, A, 1450)), List.of());

    @Test
    void fullOrPartialPaymentUpToTheDebtIsAllowed() {
        assertThatCode(() -> policy.validate(B, B, A, Money.of(1450, "EUR"), "EUR", balances))
                .doesNotThrowAnyException();
        assertThatCode(() -> policy.validate(B, B, A, Money.of(500, "EUR"), "EUR", balances))
                .doesNotThrowAnyException();
    }

    @Test
    void payingMoreThanOwedIsRejectedWithTheOpenAmount() {
        assertDomainError(() -> policy.validate(B, B, A, Money.of(1451, "EUR"), "EUR", balances),
                ErrorCode.SETTLEMENT_EXCEEDS_BALANCE)
                .satisfies(e -> Assertions.assertThat(((DomainException) e).details())
                        .containsEntry("owedMinor", 1450L).containsEntry("requestedMinor", 1451L));
    }

    @Test
    void theCreditorCannotSettleInTheWrongDirection() {
        assertDomainError(() -> policy.validate(A, A, B, Money.of(100, "EUR"), "EUR", balances),
                ErrorCode.SETTLEMENT_EXCEEDS_BALANCE);
    }

    @Test
    void someoneWhoOwesNothingCannotSettle() {
        assertDomainError(() -> policy.validate(D, D, A, Money.of(100, "EUR"), "EUR", balances),
                ErrorCode.SETTLEMENT_EXCEEDS_BALANCE);
    }

    @Test
    void onlyTheDebtorCanRecordIt() {
        assertDomainError(() -> policy.validate(A, B, A, Money.of(1450, "EUR"), "EUR", balances),
                ErrorCode.FORBIDDEN);
        assertDomainError(() -> policy.validate(D, B, A, Money.of(1450, "EUR"), "EUR", balances),
                ErrorCode.FORBIDDEN);
    }

    @Test
    void planCurrencyMustBeValid() {
        assertDomainError(() -> policy.validate(B, B, A, Money.of(1450, "EUR"), null, balances),
                ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> policy.validate(B, B, A, Money.of(1450, "EUR"), "eur", balances),
                ErrorCode.VALIDATION_FAILED);
    }

    @Test
    void mustBeInPlanCurrency() {
        assertDomainError(() -> policy.validate(B, B, A, Money.of(1450, "USD"), "EUR", balances),
                ErrorCode.CURRENCY_MISMATCH);
    }

    @Test
    void zeroNegativeOrSelfPaymentsAreInvalid() {
        assertDomainError(() -> policy.validate(B, B, A, Money.of(0, "EUR"), "EUR", balances),
                ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> policy.validate(B, B, A, Money.of(-100, "EUR"), "EUR", balances),
                ErrorCode.VALIDATION_FAILED);
        assertDomainError(() -> policy.validate(B, B, B, Money.of(100, "EUR"), "EUR", balances),
                ErrorCode.VALIDATION_FAILED);
    }
}
