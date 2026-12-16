package com.planplaytogether.expense.api;

import com.planplaytogether.expense.api.dto.CreateExpenseRequest;
import com.planplaytogether.expense.api.dto.FxRequest;
import com.planplaytogether.expense.api.dto.ParticipantRequest;
import com.planplaytogether.expense.api.dto.UpdateExpenseRequest;
import com.planplaytogether.expense.domain.SplitParticipant;
import com.planplaytogether.expense.service.ExpenseInput;
import com.planplaytogether.expense.service.FxInput;
import java.util.List;

/** Maps validated expense requests to the service's {@link ExpenseInput}. */
final class ExpenseRequests {

    private ExpenseRequests() {
    }

    static ExpenseInput toInput(CreateExpenseRequest r) {
        return new ExpenseInput(r.title(), r.eventId(), r.paidBy(), r.original().amountMinor(),
                r.original().currency(), fx(r.fx()), r.splitType(), participants(r.participants()),
                r.receiptMediaId());
    }

    static ExpenseInput toInput(UpdateExpenseRequest r) {
        return new ExpenseInput(r.title(), r.eventId(), r.paidBy(), r.original().amountMinor(),
                r.original().currency(), fx(r.fx()), r.splitType(), participants(r.participants()),
                r.receiptMediaId());
    }

    private static FxInput fx(FxRequest fx) {
        return fx == null ? null : new FxInput(fx.rate(), fx.source(), fx.asOf());
    }

    private static List<SplitParticipant> participants(List<ParticipantRequest> participants) {
        return participants.stream()
                .map(p -> new SplitParticipant(p.userId(), p.amountMinor(), p.shares()))
                .toList();
    }
}
