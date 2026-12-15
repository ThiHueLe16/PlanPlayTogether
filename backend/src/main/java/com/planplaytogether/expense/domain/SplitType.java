package com.planplaytogether.expense.domain;

/** How an expense total is divided among its participants (column {@code expenses.split_type}). */
public enum SplitType {
    /** Same share for everyone; remainder cents one each to the first participants by user id. */
    EQUAL,
    /** Each participant's amount is given; amounts must add up to the total. */
    EXACT,
    /** Proportional to integer weights; largest-remainder rounding, ties by user id. */
    SHARES
}
