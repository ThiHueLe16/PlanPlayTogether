package com.planplaytogether.expense.domain;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static com.planplaytogether.expense.domain.TestUsers.A;
import static com.planplaytogether.expense.domain.TestUsers.B;
import static com.planplaytogether.expense.domain.TestUsers.C;
import static com.planplaytogether.expense.domain.TestUsers.D;
import static com.planplaytogether.expense.domain.TestUsers.HIGH;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import java.util.List;
import org.junit.jupiter.api.Nested;
import org.junit.jupiter.api.Test;

class SplitCalculatorTest {

    private final SplitCalculator calculator = new SplitCalculator();

    @Nested
    class Equal {

        @Test
        void tenEurosThreeWaysGivesTheExtraCentToTheLowestUserId() {
            List<SplitShare> shares = calculator.split(1000, SplitType.EQUAL,
                    List.of(SplitParticipant.equal(C), SplitParticipant.equal(A), SplitParticipant.equal(B)));

            assertThat(shares).containsExactly(
                    new SplitShare(A, 334, null), new SplitShare(B, 333, null), new SplitShare(C, 333, null));
        }

        @Test
        void oneCentThreeWaysGivesZeroSharesToTheOthers() {
            assertThat(calculator.split(1, SplitType.EQUAL,
                    List.of(SplitParticipant.equal(A), SplitParticipant.equal(B), SplitParticipant.equal(C))))
                    .extracting(SplitShare::shareMinor).containsExactly(1L, 0L, 0L);
        }

        @Test
        void onlySelectedParticipantsGetARowSoANonParticipantOwesNothing() {
            // Plan has A, B, C, D. Dinner: only A, B, C attended; A paid €45.00.
            List<SplitShare> shares = calculator.split(4500, SplitType.EQUAL,
                    List.of(SplitParticipant.equal(A), SplitParticipant.equal(B), SplitParticipant.equal(C)));

            assertThat(shares).extracting(SplitShare::shareMinor).containsExactly(1500L, 1500L, 1500L);
            assertThat(shares).extracting(SplitShare::userId).doesNotContain(D);
        }

        @Test
        void remainderOrderUsesCanonicalStringOrderNotSignedUuidCompare() {
            // HIGH ("f…") sorts first under UUID.compareTo but last in canonical order, so it gets no extra cent.
            List<SplitShare> shares = calculator.split(101, SplitType.EQUAL,
                    List.of(SplitParticipant.equal(HIGH), SplitParticipant.equal(A)));

            assertThat(shares).containsExactly(new SplitShare(A, 51, null), new SplitShare(HIGH, 50, null));
        }

        @Test
        void amountsOrSharesAreNotAllowed() {
            assertDomainError(() -> calculator.split(100, SplitType.EQUAL, List.of(SplitParticipant.exact(A, 100))),
                    ErrorCode.VALIDATION_FAILED);
            assertDomainError(() -> calculator.split(100, SplitType.EQUAL, List.of(SplitParticipant.weighted(A, 1))),
                    ErrorCode.VALIDATION_FAILED);
        }
    }

    @Nested
    class Exact {

        @Test
        void keepsGivenAmountsWhenTheyAddUp() {
            assertThat(calculator.split(9600, SplitType.EXACT,
                    List.of(SplitParticipant.exact(B, 3600), SplitParticipant.exact(A, 6000))))
                    .containsExactly(new SplitShare(A, 6000, null), new SplitShare(B, 3600, null));
        }

        @Test
        void allowsAZeroAmountForSomeoneIncluded() {
            assertThat(calculator.split(500, SplitType.EXACT,
                    List.of(SplitParticipant.exact(A, 500), SplitParticipant.exact(B, 0))))
                    .extracting(SplitShare::shareMinor).containsExactly(500L, 0L);
        }

        @Test
        void sumMismatchIsReported() {
            assertDomainError(() -> calculator.split(9600, SplitType.EXACT,
                    List.of(SplitParticipant.exact(A, 6000), SplitParticipant.exact(B, 3500))),
                    ErrorCode.SPLIT_SUM_MISMATCH)
                    .hasMessageContaining("add up");
        }

        @Test
        void overflowingAmountsAreASumMismatchNotACrash() {
            assertDomainError(() -> calculator.split(100, SplitType.EXACT,
                    List.of(SplitParticipant.exact(A, Long.MAX_VALUE), SplitParticipant.exact(B, Long.MAX_VALUE))),
                    ErrorCode.SPLIT_SUM_MISMATCH);
        }

        @Test
        void negativeOrMissingAmountsAreInvalid() {
            assertDomainError(() -> calculator.split(100, SplitType.EXACT,
                    List.of(SplitParticipant.exact(A, 150), SplitParticipant.exact(B, -50))),
                    ErrorCode.VALIDATION_FAILED);
            assertDomainError(() -> calculator.split(100, SplitType.EXACT, List.of(SplitParticipant.equal(A))),
                    ErrorCode.VALIDATION_FAILED);
        }

        @Test
        void sharesFieldIsNotAllowed() {
            assertDomainError(() -> calculator.split(100, SplitType.EXACT,
                    List.of(new SplitParticipant(A, 100L, 1))), ErrorCode.VALIDATION_FAILED);
        }
    }

    @Nested
    class Shares {

        @Test
        void largestRemainderGetsTheLeftoverCent() {
            // 1001 by 2:1:1 → 500.5, 250.25, 250.25 → floors 500/250/250, leftover 1 → A (largest remainder)
            assertThat(calculator.split(1001, SplitType.SHARES, List.of(
                    SplitParticipant.weighted(A, 2), SplitParticipant.weighted(B, 1), SplitParticipant.weighted(C, 1))))
                    .containsExactly(new SplitShare(A, 501, 2), new SplitShare(B, 250, 1), new SplitShare(C, 250, 1));
        }

        @Test
        void tiedRemaindersGoByUserId() {
            // 1000 by 1:1:1 → 333.33 each, leftover 1 → lowest user id
            assertThat(calculator.split(1000, SplitType.SHARES, List.of(
                    SplitParticipant.weighted(C, 1), SplitParticipant.weighted(B, 1), SplitParticipant.weighted(A, 1))))
                    .extracting(SplitShare::userId, SplitShare::shareMinor)
                    .containsExactly(
                            org.assertj.core.groups.Tuple.tuple(A, 334L),
                            org.assertj.core.groups.Tuple.tuple(B, 333L),
                            org.assertj.core.groups.Tuple.tuple(C, 333L));
        }

        @Test
        void largestRemainderBeatsUserIdOrder() {
            // 100 by 1:2 → 33.33 / 66.67 → floors 33/66, leftover 1 → B (remainder .67) even though A sorts first
            assertThat(calculator.split(100, SplitType.SHARES,
                    List.of(SplitParticipant.weighted(A, 1), SplitParticipant.weighted(B, 2))))
                    .extracting(SplitShare::shareMinor).containsExactly(33L, 67L);
        }

        @Test
        void hugeWeightsAndTotalsDoNotOverflow() {
            List<SplitShare> shares = calculator.split(Long.MAX_VALUE, SplitType.SHARES, List.of(
                    SplitParticipant.weighted(A, Integer.MAX_VALUE), SplitParticipant.weighted(B, Integer.MAX_VALUE)));

            assertThat(shares.get(0).shareMinor() + shares.get(1).shareMinor()).isEqualTo(Long.MAX_VALUE);
        }

        @Test
        void zeroOrMissingSharesAreInvalid() {
            assertDomainError(() -> calculator.split(100, SplitType.SHARES, List.of(SplitParticipant.weighted(A, 0))),
                    ErrorCode.VALIDATION_FAILED);
            assertDomainError(() -> calculator.split(100, SplitType.SHARES, List.of(SplitParticipant.equal(A))),
                    ErrorCode.VALIDATION_FAILED);
        }

        @Test
        void amountFieldIsNotAllowed() {
            assertDomainError(() -> calculator.split(100, SplitType.SHARES,
                    List.of(new SplitParticipant(A, 100L, 1))), ErrorCode.VALIDATION_FAILED);
        }
    }

    @Nested
    class InvalidInput {

        @Test
        void noParticipants() {
            assertDomainError(() -> calculator.split(100, SplitType.EQUAL, List.of()), ErrorCode.NO_PARTICIPANTS);
            assertDomainError(() -> calculator.split(100, SplitType.EQUAL, null), ErrorCode.NO_PARTICIPANTS);
        }

        @Test
        void duplicateParticipant() {
            assertDomainError(() -> calculator.split(100, SplitType.EQUAL,
                    List.of(SplitParticipant.equal(A), SplitParticipant.equal(A))), ErrorCode.VALIDATION_FAILED);
        }

        @Test
        void nonPositiveTotalOrMissingType() {
            assertDomainError(() -> calculator.split(0, SplitType.EQUAL, List.of(SplitParticipant.equal(A))),
                    ErrorCode.VALIDATION_FAILED);
            assertDomainError(() -> calculator.split(-100, SplitType.EQUAL, List.of(SplitParticipant.equal(A))),
                    ErrorCode.VALIDATION_FAILED);
            assertDomainError(() -> calculator.split(100, null, List.of(SplitParticipant.equal(A))),
                    ErrorCode.VALIDATION_FAILED);
        }
    }
}
