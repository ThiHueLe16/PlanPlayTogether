package com.planplaytogether.plan.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.money.CurrencyMinorUnits;
import com.planplaytogether.common.validation.TextInput;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;

/**
 * Field rules shared by plan create and update; they mirror the schema's CHECKs ({@code plans_dates_ordered},
 * {@code plans_max_length}) so users get {@code VALIDATION_FAILED} instead of a database error.
 */
final class PlanFieldRules {

    static final int TITLE_MAX = 100;
    static final int DESCRIPTION_MAX = 2000;
    static final int DESTINATION_MAX = 120;
    static final int MAX_SPAN_DAYS = 365;

    private PlanFieldRules() {
    }

    static String title(String raw) {
        return TextInput.requiredLine(raw, "title", TITLE_MAX);
    }

    static String description(String raw) {
        return TextInput.optional(raw, "description", DESCRIPTION_MAX, true);
    }

    static String destination(String raw) {
        return TextInput.optional(raw, "destination", DESTINATION_MAX, false);
    }

    static void dates(LocalDate startDate, LocalDate endDate) {
        if (endDate.isBefore(startDate)) {
            throw DomainException.invalidField("endDate", "must not be before startDate");
        }
        if (ChronoUnit.DAYS.between(startDate, endDate) > MAX_SPAN_DAYS) {
            throw DomainException.invalidField("endDate", "a plan can span at most 366 days");
        }
    }

    /** Only currencies on the fixed {@link CurrencyMinorUnits} allowlist. */
    static String currency(String raw) {
        String code = raw == null ? "" : raw.strip();
        if (!CurrencyMinorUnits.supportedCodes().contains(code)) {
            throw DomainException.invalidField("currency", "is not a supported currency");
        }
        return code;
    }
}
