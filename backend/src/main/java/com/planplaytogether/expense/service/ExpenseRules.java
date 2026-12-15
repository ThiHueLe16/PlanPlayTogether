package com.planplaytogether.expense.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.money.FxConverter;
import com.planplaytogether.common.money.FxRate;
import com.planplaytogether.common.money.FxRateSource;
import com.planplaytogether.common.money.FxSnapshot;
import com.planplaytogether.common.money.Money;
import com.planplaytogether.common.validation.TextInput;
import com.planplaytogether.expense.domain.ExpenseDetails;
import com.planplaytogether.expense.domain.ExpenseTerms;
import com.planplaytogether.expense.domain.SplitCalculator;
import com.planplaytogether.expense.domain.SplitShare;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Optional;

/**
 * Turns an {@link ExpenseInput} into checked {@link ExpenseDetails} and {@link ExpenseTerms} (contract §8): text
 * rules, the FX snapshot ({@link FxConverter}) and the split ({@link SplitCalculator}). Membership and the event link
 * are checked by {@link ExpenseService}, which holds the locks.
 */
final class ExpenseRules {

    static final int TITLE_MAX = 120;

    private static final FxConverter CONVERTER = new FxConverter();
    private static final SplitCalculator SPLITTER = new SplitCalculator();

    private ExpenseRules() {
    }

    static ExpenseDetails details(ExpenseInput input) {
        String title = TextInput.requiredLine(input.title(), "title", TITLE_MAX);
        if (input.receiptMediaId() != null) {   // until the media module exists there is nothing to point at
            throw DomainException.invalidField("receiptMediaId", "receipts are not supported yet");
        }
        return new ExpenseDetails(title, input.eventId(), null);
    }

    static ExpenseTerms terms(ExpenseInput input, String planCurrency) {
        if (input.originalCurrency() == null
                || !CurrencyMinorUnits.supportedCodes().contains(input.originalCurrency())) {
            throw DomainException.invalidField("original.currency", "is not a supported currency");
        }
        Money original = Money.of(input.originalAmountMinor(), input.originalCurrency());
        FxSnapshot snapshot = CONVERTER.convert(original, planCurrency, Optional.ofNullable(rateOf(input.fx())));
        List<SplitShare> shares = SPLITTER.split(snapshot.converted().amountMinor(), input.splitType(),
                input.participants());
        return new ExpenseTerms(input.paidBy(), snapshot, input.splitType(), shares);
    }

    private static FxRate rateOf(FxInput fx) {
        if (fx == null) {
            return null;
        }
        if (fx.source() == FxRateSource.NONE) {
            throw DomainException.invalidField("fx.source", "must be SUGGESTED or MANUAL");
        }
        if (fx.source() == FxRateSource.SUGGESTED && fx.asOf() == null) {
            throw DomainException.invalidField("fx.asOf", "is required for a suggested rate");
        }
        try {
            // Stored as TIMESTAMPTZ (microseconds): truncate now so the answer equals what a reload returns.
            return FxRate.parse(fx.rate(), fx.source(),
                    fx.asOf() == null ? null : fx.asOf().truncatedTo(ChronoUnit.MICROS));
        } catch (DomainException ex) {
            if (ex.code() != ErrorCode.VALIDATION_FAILED) {
                throw ex;
            }
            throw DomainException.invalidField("fx.rate",
                    "must be a decimal string > 0 with up to 10 integer digits and 8 decimals");
        }
    }
}
