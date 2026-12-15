package com.planplaytogether.plan.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.util.List;

/** Asserts a {@code 400 VALIDATION_FAILED} on exactly one field. */
final class PlanRulesTestSupport {

    private PlanRulesTestSupport() {
    }

    static void expectFieldError(Runnable call, String field) {
        assertThatThrownBy(call::run)
                .isInstanceOfSatisfying(DomainException.class, ex -> {
                    assertThat(ex.code()).isEqualTo(ErrorCode.VALIDATION_FAILED);
                    @SuppressWarnings("unchecked")
                    List<FieldErrorDetail> errors = (List<FieldErrorDetail>) ex.details().get("fieldErrors");
                    assertThat(errors).extracting(FieldErrorDetail::field).containsExactly(field);
                });
    }
}
