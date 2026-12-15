package com.planplaytogether.expense.domain;

import java.util.UUID;

/**
 * Fixed user ids whose canonical order is A &lt; B &lt; C &lt; D &lt; HIGH. HIGH starts with 'f': with
 * {@link UUID#compareTo} (signed) it would sort FIRST, so tests using it prove we use canonical string order.
 */
final class TestUsers {

    static final UUID A = UUID.fromString("00000000-0000-7000-8000-00000000000a");
    static final UUID B = UUID.fromString("00000000-0000-7000-8000-00000000000b");
    static final UUID C = UUID.fromString("00000000-0000-7000-8000-00000000000c");
    static final UUID D = UUID.fromString("00000000-0000-7000-8000-00000000000d");
    static final UUID HIGH = UUID.fromString("f0000000-0000-7000-8000-000000000001");

    private TestUsers() {
    }
}
