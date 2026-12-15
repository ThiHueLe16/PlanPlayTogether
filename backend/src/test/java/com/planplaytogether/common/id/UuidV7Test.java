package com.planplaytogether.common.id;

import static org.assertj.core.api.Assertions.assertThat;

import java.util.HashSet;
import java.util.Set;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class UuidV7Test {

    @Test
    void hasVersion7AndIetfVariant() {
        UUID id = UuidV7.generate();
        assertThat(id.version()).isEqualTo(7);
        assertThat(id.variant()).isEqualTo(2);
    }

    @Test
    void embedsTheTimestampInTheTopBits() {
        long millis = 1_765_000_000_000L;
        UUID id = UuidV7.fromMillis(millis);
        assertThat(id.getMostSignificantBits() >>> 16).isEqualTo(millis);
    }

    @Test
    void laterMillisecondsSortAfterEarlierOnesAsStrings() {
        UUID earlier = UuidV7.fromMillis(1_765_000_000_000L);
        UUID later = UuidV7.fromMillis(1_765_000_000_001L);
        // Lower-case string order = PostgreSQL uuid order, which is what makes v7 B-tree friendly.
        assertThat(earlier.toString()).isLessThan(later.toString());
    }

    @Test
    void doesNotRepeat() {
        Set<UUID> ids = new HashSet<>();
        for (int i = 0; i < 10_000; i++) {
            ids.add(UuidV7.generate());
        }
        assertThat(ids).hasSize(10_000);
    }
}
