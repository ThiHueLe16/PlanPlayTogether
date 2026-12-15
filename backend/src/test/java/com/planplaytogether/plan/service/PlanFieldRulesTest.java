package com.planplaytogether.plan.service;

import static com.planplaytogether.common.error.DomainAssertions.assertFieldError;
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
        assertFieldError(() -> PlanFieldRules.dates(START, START.minusDays(1)), "endDate");
    }

    @Test
    void planSpansAtMost366Days() {
        assertThatCode(() -> PlanFieldRules.dates(START, START.plusDays(365))).doesNotThrowAnyException();
        assertFieldError(() -> PlanFieldRules.dates(START, START.plusDays(366)), "endDate");
    }

    @Test
    void currencyMustBeOnTheAllowlist() {
        assertThat(PlanFieldRules.currency(" JPY ")).isEqualTo("JPY");
        assertFieldError(() -> PlanFieldRules.currency("eur"), "currency");
        assertFieldError(() -> PlanFieldRules.currency("XXX"), "currency");
        assertFieldError(() -> PlanFieldRules.currency(null), "currency");
    }

    @Test
    void textFieldsUseTheirLimitsAndNames() {
        assertThat(PlanFieldRules.title(" Trip ")).isEqualTo("Trip");
        assertFieldError(() -> PlanFieldRules.title("x".repeat(101)), "title");
        assertFieldError(() -> PlanFieldRules.destination("x".repeat(121)), "destination");
        assertFieldError(() -> PlanFieldRules.destination("a\nb"), "destination");
        assertThat(PlanFieldRules.description("a\nb")).isEqualTo("a\nb");
        assertFieldError(() -> PlanFieldRules.description("x".repeat(2001)), "description");
    }
}
