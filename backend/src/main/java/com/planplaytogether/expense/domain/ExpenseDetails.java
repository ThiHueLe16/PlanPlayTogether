package com.planplaytogether.expense.domain;

import java.util.UUID;

/** What an expense says without affecting balances: title, event link, receipt. Always editable. */
public record ExpenseDetails(String title, UUID eventId, UUID receiptMediaId) {
}
