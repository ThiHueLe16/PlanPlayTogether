package com.planplaytogether.plan.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.pagination.InstantIdCursor;
import com.planplaytogether.plan.domain.PlanListSort;
import com.planplaytogether.plan.domain.PlanStatusFilter;
import com.planplaytogether.plan.repository.PlanListKey;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class PlanListCursorTest {

    private static final LocalDate TODAY = LocalDate.of(2030, 6, 15);
    private static final PlanListKey KEY = new PlanListKey(1, -21_715, -21_710,
            UUID.fromString("f0000000-0000-7000-8000-000000000001"));

    @Test
    void roundTripsItsPosition() {
        String cursor = new PlanListCursor(PlanListSort.SMART, PlanStatusFilter.ALL, TODAY, KEY).encode();

        assertThat(PlanListCursor.decode(cursor, PlanListSort.SMART, PlanStatusFilter.ALL, TODAY)).isEqualTo(KEY);
    }

    @Test
    void onlyContinuesTheOrderThatMadeIt() {
        String cursor = new PlanListCursor(PlanListSort.SMART, PlanStatusFilter.UPCOMING, TODAY, KEY).encode();

        assertRejected(cursor, PlanListSort.NEWEST_FIRST, PlanStatusFilter.UPCOMING, TODAY);
        assertRejected(cursor, PlanListSort.SMART, PlanStatusFilter.PAST, TODAY);
        assertRejected(cursor, PlanListSort.SMART, PlanStatusFilter.UPCOMING, TODAY.plusDays(1));
    }

    @Test
    void rejectsAnythingElse() {
        String joinedOrder = new InstantIdCursor(Instant.parse("2030-01-01T00:00:00Z"), KEY.id()).encode();

        assertRejected(joinedOrder, PlanListSort.SMART, PlanStatusFilter.ALL, TODAY);
        assertRejected("not-base64!", PlanListSort.SMART, PlanStatusFilter.ALL, TODAY);
        assertRejected("ZDE6U01BUlQ", PlanListSort.SMART, PlanStatusFilter.ALL, TODAY);   // "d1:SMART"
    }

    private static void assertRejected(String cursor, PlanListSort sort, PlanStatusFilter status, LocalDate today) {
        assertThatThrownBy(() -> PlanListCursor.decode(cursor, sort, status, today))
                .isInstanceOfSatisfying(DomainException.class,
                        ex -> assertThat(ex.code()).isEqualTo(ErrorCode.VALIDATION_FAILED));
    }
}
