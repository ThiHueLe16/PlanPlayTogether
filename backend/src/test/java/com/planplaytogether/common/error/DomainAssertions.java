package com.planplaytogether.common.error;

import static org.assertj.core.api.Assertions.assertThatThrownBy;

import org.assertj.core.api.AbstractThrowableAssert;
import org.assertj.core.api.ThrowableAssert.ThrowingCallable;

/** Asserts that domain code fails with a specific contract error code. */
public final class DomainAssertions {

    private DomainAssertions() {
    }

    public static AbstractThrowableAssert<?, ? extends Throwable> assertDomainError(ThrowingCallable call,
                                                                                   ErrorCode expected) {
        return assertThatThrownBy(call)
                .isInstanceOf(DomainException.class)
                .satisfies(e -> org.assertj.core.api.Assertions.assertThat(((DomainException) e).code())
                        .isEqualTo(expected));
    }

    /** Asserts a {@code 400 VALIDATION_FAILED} with exactly one field error, on {@code field}. */
    public static void assertFieldError(ThrowingCallable call, String field) {
        assertThatThrownBy(call)
                .isInstanceOfSatisfying(DomainException.class, ex -> {
                    org.assertj.core.api.Assertions.assertThat(ex.code()).isEqualTo(ErrorCode.VALIDATION_FAILED);
                    @SuppressWarnings("unchecked")
                    java.util.List<FieldErrorDetail> errors = (java.util.List<FieldErrorDetail>) ex.details().get("fieldErrors");
                    org.assertj.core.api.Assertions.assertThat(errors).extracting(FieldErrorDetail::field).containsExactly(field);
                });
    }
}
