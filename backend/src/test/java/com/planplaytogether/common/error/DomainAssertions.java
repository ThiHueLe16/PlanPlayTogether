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
}
