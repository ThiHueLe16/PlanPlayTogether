package com.planplaytogether.plan.service;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.fasterxml.jackson.annotation.JsonUnwrapped;
import com.planplaytogether.plan.PlanRole;
import com.planplaytogether.user.UserSummary;
import java.time.LocalDate;
import java.util.List;

/** The contract's {@code PlanDetail} = {@code PlanSummary} fields + these (§6), returned as-is by the API. */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record PlanDetailView(
        @JsonUnwrapped PlanSummaryView summary,
        String description,
        List<LocalDate> days,
        PlanRole myRole,
        UserSummary createdBy,
        long version) {
}
