package com.planplaytogether.expense.domain;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.money.Money;
import java.util.Map;
import java.util.Objects;
import java.util.UUID;

/**
 * Rules for creating a settlement ("I paid you back"), checked against the current pairwise balances:
 * only the debtor creates it ({@code FORBIDDEN}), two different people, plan currency ({@code CURRENCY_MISMATCH}),
 * amount &gt; 0 and at most what the debtor currently owes the creditor ({@code SETTLEMENT_EXCEEDS_BALANCE}).
 * Partial payments are fine.
 *
 * <p>Checked only at creation. Confirming later is not re-checked: if the balance shrank meanwhile (an expense was
 * deleted), the money still really moved, so the pair correctly flips and the creditor now owes the difference.
 * "One pending settlement per pair" is enforced by a unique index and mapped to {@code SETTLEMENT_ALREADY_PENDING}.
 */
public final class SettlementCreationPolicy {

    public void validate(UUID actor, UUID debtor, UUID creditor, Money amount, String planCurrency,
                         PairwiseBalances balances) {
        Objects.requireNonNull(actor, "actor");
        Objects.requireNonNull(debtor, "debtor");
        Objects.requireNonNull(creditor, "creditor");
        Objects.requireNonNull(amount, "amount");
        Objects.requireNonNull(balances, "balances");
        CurrencyMinorUnits.requireValid(planCurrency);

        if (!actor.equals(debtor)) {
            throw new DomainException(ErrorCode.FORBIDDEN, "Only the person who paid can record a settlement.");
        }
        if (debtor.equals(creditor)) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "You cannot settle up with yourself.");
        }
        if (!amount.currency().equals(planCurrency)) {
            throw new DomainException(ErrorCode.CURRENCY_MISMATCH,
                    "Settlements are recorded in the plan currency (" + planCurrency + ").",
                    Map.of("expected", planCurrency, "actual", amount.currency()));
        }
        if (!amount.isPositive()) {
            throw new DomainException(ErrorCode.VALIDATION_FAILED, "The amount must be greater than 0.",
                    Map.of("amountMinor", amount.amountMinor()));
        }
        long owed = balances.debtOf(debtor, creditor);
        if (amount.amountMinor() > owed) {
            throw new DomainException(ErrorCode.SETTLEMENT_EXCEEDS_BALANCE,
                    "That is more than you currently owe.",
                    Map.of("owedMinor", owed, "requestedMinor", amount.amountMinor()));
        }
    }
}
