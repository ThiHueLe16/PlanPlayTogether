package com.planplaytogether.common.id;

import java.security.SecureRandom;
import java.util.UUID;

/**
 * Generates RFC 9562 version-7 UUIDs (48-bit Unix-millisecond timestamp + 74 random bits). Time-ordered ids keep
 * B-tree inserts local. Use it where an id is needed before or outside JPA (e.g. native {@code INSERT … ON CONFLICT});
 * entities use Hibernate's {@code @UuidGenerator(style = VERSION_7)}.
 */
public final class UuidV7 {

    private static final SecureRandom RANDOM = new SecureRandom();

    private UuidV7() {
    }

    public static UUID generate() {
        return fromMillis(System.currentTimeMillis());
    }

    static UUID fromMillis(long epochMillis) {
        long randA = RANDOM.nextInt(1 << 12);
        long msb = (epochMillis << 16) | (0x7L << 12) | randA;
        long lsb = (RANDOM.nextLong() & 0x3FFF_FFFF_FFFF_FFFFL) | 0x8000_0000_0000_0000L;   // IETF variant 10xx
        return new UUID(msb, lsb);
    }
}
