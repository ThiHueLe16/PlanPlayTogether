package com.planplaytogether.expense.domain;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static com.planplaytogether.expense.domain.TestUsers.A;
import static com.planplaytogether.expense.domain.TestUsers.B;
import static com.planplaytogether.expense.domain.TestUsers.C;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.CsvSource;
import org.junit.jupiter.params.provider.EnumSource;

class SettlementStateMachineTest {

    // B (debtor) paid A (creditor) back.
    private static final UUID DEBTOR = B;
    private static final UUID CREDITOR = A;

    private final SettlementStateMachine machine = new SettlementStateMachine();

    @ParameterizedTest(name = "PENDING --{0} by {1}--> {2}")
    @CsvSource({"CONFIRM, CREDITOR, CONFIRMED", "REJECT, CREDITOR, REJECTED", "CANCEL, DEBTOR, CANCELLED"})
    void legalTransitionsFromPending(SettlementAction action, String role, SettlementStatus expected) {
        UUID actor = role.equals("CREDITOR") ? CREDITOR : DEBTOR;

        assertThat(machine.transition(SettlementStatus.PENDING_CONFIRMATION, action, actor, DEBTOR, CREDITOR))
                .isEqualTo(expected);
    }

    @ParameterizedTest(name = "{0} cannot be confirmed, rejected or cancelled")
    @EnumSource(value = SettlementStatus.class, names = {"CONFIRMED", "REJECTED", "CANCELLED"})
    void terminalStatesAcceptNoAction(SettlementStatus terminal) {
        assertDomainError(() -> machine.transition(terminal, SettlementAction.CONFIRM, CREDITOR, DEBTOR, CREDITOR),
                ErrorCode.INVALID_SETTLEMENT_TRANSITION);
        assertDomainError(() -> machine.transition(terminal, SettlementAction.REJECT, CREDITOR, DEBTOR, CREDITOR),
                ErrorCode.INVALID_SETTLEMENT_TRANSITION);
        assertDomainError(() -> machine.transition(terminal, SettlementAction.CANCEL, DEBTOR, DEBTOR, CREDITOR),
                ErrorCode.INVALID_SETTLEMENT_TRANSITION);
    }

    @Test
    void debtorCannotConfirmOrRejectTheirOwnPayment() {
        assertDomainError(() -> machine.transition(SettlementStatus.PENDING_CONFIRMATION, SettlementAction.CONFIRM,
                DEBTOR, DEBTOR, CREDITOR), ErrorCode.FORBIDDEN);
        assertDomainError(() -> machine.transition(SettlementStatus.PENDING_CONFIRMATION, SettlementAction.REJECT,
                DEBTOR, DEBTOR, CREDITOR), ErrorCode.FORBIDDEN);
    }

    @Test
    void creditorCannotCancelTheDebtorsClaim() {
        assertDomainError(() -> machine.transition(SettlementStatus.PENDING_CONFIRMATION, SettlementAction.CANCEL,
                CREDITOR, DEBTOR, CREDITOR), ErrorCode.FORBIDDEN);
    }

    @Test
    void thirdPartyIsForbiddenEvenOnTerminalSettlements() {
        assertDomainError(() -> machine.transition(SettlementStatus.CONFIRMED, SettlementAction.REJECT,
                C, DEBTOR, CREDITOR), ErrorCode.FORBIDDEN);
        assertDomainError(() -> machine.transition(SettlementStatus.PENDING_CONFIRMATION, SettlementAction.CONFIRM,
                C, DEBTOR, CREDITOR), ErrorCode.FORBIDDEN);
    }

    @Test
    void onlyPendingIsNonTerminal() {
        assertThat(SettlementStatus.PENDING_CONFIRMATION.isTerminal()).isFalse();
        assertThat(SettlementStatus.CONFIRMED.isTerminal()).isTrue();
        assertThat(SettlementStatus.REJECTED.isTerminal()).isTrue();
        assertThat(SettlementStatus.CANCELLED.isTerminal()).isTrue();
    }
}
