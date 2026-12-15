package com.planplaytogether.plan.service;

import static com.planplaytogether.plan.service.PlanRulesTestSupport.expectFieldError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;

import java.time.LocalDate;
import org.junit.jupiter.api.Test;

class PlanFieldRulesTest {

    private static final LocalDate START = LocalDate.of(2026, 12, 12);

    @Test
    void singleDayPlanIsFine() {
        assertThatCode(() -> PlanFieldRules.dates(START, START)).doesNotThrowAnyException();
    }

    @Test
    void endBeforeStartIsAnEndDateError() {
        expectFieldError(() -> PlanFieldRules.dates(START, START.minusDays(1)), "endDate");
    }

    @Test
    void planSpansAtMost366Days() {
        assertThatCode(() -> PlanFieldRules.dates(START, START.plusDays(365))).doesNotThrowAnyException();
        expectFieldError(() -> PlanFieldRules.dates(START, START.plusDays(366)), "endDate");
    }

    @Test
    void currencyMustBeOnTheAllowlist() {
        assertThat(PlanFieldRules.currency(" JPY ")).isEqualTo("JPY");
        expectFieldError(() -> PlanFieldRules.currency("eur"), "currency");
        expectFieldError(() -> PlanFieldRules.currency("XXX"), "currency");
        expectFieldError(() -> PlanFieldRules.currency(null), "currency");
    }

    @Test
    void textFieldsUseTheirLimitsAndNames() {
        assertThat(PlanFieldRules.title(" Trip ")).isEqualTo("Trip");
        expectFieldError(() -> PlanFieldRules.title("x".repeat(101)), "title");
        expectFieldError(() -> PlanFieldRules.destination("x".repeat(121)), "destination");
        expectFieldError(() -> PlanFieldRules.destination("a\nb"), "destination");
        assertThat(PlanFieldRules.description("a\nb")).isEqualTo("a\nb");
        expectFieldError(() -> PlanFieldRules.description("x".repeat(2001)), "description");
    }
}
