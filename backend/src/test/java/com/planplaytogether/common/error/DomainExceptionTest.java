package com.planplaytogether.common.error;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.HashMap;
import java.util.Map;
import org.junit.jupiter.api.Test;

class DomainExceptionTest {

    @Test
    void nullDetailValuesAreDroppedAndDetailsAreImmutable() {
        Map<String, Object> details = new HashMap<>();
        details.put("expectedMinor", 9600L);
        details.put("actualMinor", null);

        DomainException e = new DomainException(ErrorCode.SPLIT_SUM_MISMATCH, "msg", details);

        assertThat(e.details()).containsOnlyKeys("expectedMinor");
        assertThatThrownBy(() -> e.details().put("x", 1)).isInstanceOf(UnsupportedOperationException.class);
    }

    @Test
    void carriesCodeAndHttpStatus() {
        DomainException e = new DomainException(ErrorCode.SETTLEMENT_EXCEEDS_BALANCE, "Too much");

        assertThat(e.code().httpStatus()).isEqualTo(422);
        assertThat(e.getMessage()).isEqualTo("Too much");
        assertThat(e.details()).isEmpty();
    }
}
