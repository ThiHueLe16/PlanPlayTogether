package com.planplaytogether;

import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;

/**
 * Boots the whole application against real PostgreSQL and Redis. Proves that Flyway migrations apply
 * and that Hibernate's ddl-auto=validate accepts the schema.
 */
@Tag("integration")
@SpringBootTest
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
class PlanPlayTogetherApplicationIT {

    @Test
    void contextLoads() {
        // Startup itself is the assertion.
    }
}
