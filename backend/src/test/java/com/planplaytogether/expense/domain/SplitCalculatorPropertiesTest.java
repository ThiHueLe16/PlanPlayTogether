package com.planplaytogether.expense.domain;

import static org.assertj.core.api.Assertions.assertThat;

import java.math.BigInteger;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Random;
import java.util.UUID;
import net.jqwik.api.Arbitraries;
import net.jqwik.api.Arbitrary;
import net.jqwik.api.Combinators;
import net.jqwik.api.ForAll;
import net.jqwik.api.Property;
import net.jqwik.api.Provide;
import net.jqwik.api.constraints.IntRange;
import net.jqwik.api.constraints.LongRange;
import net.jqwik.api.constraints.Size;

class SplitCalculatorPropertiesTest {

    private final SplitCalculator calculator = new SplitCalculator();

    @Provide
    Arbitrary<List<UUID>> users() {
        return Combinators.combine(Arbitraries.longs(), Arbitraries.longs()).as(UUID::new)
                .list().uniqueElements().ofMinSize(1).ofMaxSize(30);
    }

    /** Deterministic, well-spread ids (msb sign varies) so jqwik can shrink and replay failures. */
    private static UUID userNo(int i) {
        return new UUID(i * 0x9E3779B97F4A7C15L, i);
    }

    @Property
    void equalSharesSumToTotalAndDifferByAtMostOne(@ForAll @LongRange(min = 1, max = 10_000_000_000L) long total,
                                                   @ForAll("users") List<UUID> users) {
        List<SplitShare> shares = calculator.split(total, SplitType.EQUAL,
                users.stream().map(SplitParticipant::equal).toList());

        assertThat(shares).hasSize(users.size());
        assertThat(shares.stream().mapToLong(SplitShare::shareMinor).sum()).isEqualTo(total);
        long max = shares.stream().mapToLong(SplitShare::shareMinor).max().orElseThrow();
        long min = shares.stream().mapToLong(SplitShare::shareMinor).min().orElseThrow();
        assertThat(max - min).isLessThanOrEqualTo(1);
        assertThat(shares).allSatisfy(s -> assertThat(s.shareMinor()).isNotNegative());
    }

    @Property
    void sharesSumToTotalAndStayWithinOneUnitOfTheExactProportion(
            @ForAll @LongRange(min = 1, max = 10_000_000_000L) long total,
            @ForAll @Size(min = 1, max = 20) List<@IntRange(min = 1, max = 1000) Integer> weights) {
        List<SplitParticipant> participants = new ArrayList<>();
        for (int i = 0; i < weights.size(); i++) {
            participants.add(SplitParticipant.weighted(userNo(i), weights.get(i)));
        }
        List<SplitShare> shares = calculator.split(total, SplitType.SHARES, participants);

        assertThat(shares.stream().mapToLong(SplitShare::shareMinor).sum()).isEqualTo(total);
        BigInteger totalWeight = BigInteger.valueOf(weights.stream().mapToLong(Integer::longValue).sum());
        for (SplitShare share : shares) {
            BigInteger floor = BigInteger.valueOf(total).multiply(BigInteger.valueOf(share.sharesWeight()))
                    .divide(totalWeight);
            long delta = share.shareMinor() - floor.longValueExact();
            assertThat(delta).isBetween(0L, 1L);
        }
    }

    @Property
    void resultDoesNotDependOnInputOrder(@ForAll @LongRange(min = 1, max = 1_000_000L) long total,
                                         @ForAll @Size(min = 2, max = 15)
                                         List<@IntRange(min = 1, max = 5) Integer> weights,   // many ties
                                         @ForAll long seed) {
        List<SplitParticipant> participants = new ArrayList<>();
        for (int i = 0; i < weights.size(); i++) {
            participants.add(SplitParticipant.weighted(userNo(i), weights.get(i)));
        }
        List<SplitParticipant> shuffled = new ArrayList<>(participants);
        Collections.shuffle(shuffled, new Random(seed));

        assertThat(calculator.split(total, SplitType.SHARES, shuffled))
                .isEqualTo(calculator.split(total, SplitType.SHARES, participants));
        assertThat(calculator.split(total, SplitType.EQUAL,
                shuffled.stream().map(p -> SplitParticipant.equal(p.userId())).toList()))
                .isEqualTo(calculator.split(total, SplitType.EQUAL,
                        participants.stream().map(p -> SplitParticipant.equal(p.userId())).toList()));
    }
}
