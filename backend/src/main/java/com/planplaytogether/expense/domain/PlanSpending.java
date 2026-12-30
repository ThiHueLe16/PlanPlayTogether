package com.planplaytogether.expense.domain;

import java.util.List;

/** Everything the group spent in a plan ({@code totalMinor}), and where each person stands in it. */
public record PlanSpending(long totalMinor, List<PersonSpending> people) {

    public PlanSpending {
        people = List.copyOf(people);
    }
}
