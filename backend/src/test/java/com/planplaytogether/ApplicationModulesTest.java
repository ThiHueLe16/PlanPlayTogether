package com.planplaytogether;

import org.junit.jupiter.api.Test;
import org.springframework.modulith.core.ApplicationModules;

/**
 * Fails the build when a module reaches into another module's internals
 * (anything other than its root package or the open {@code common} module).
 */
class ApplicationModulesTest {

    @Test
    void moduleBoundariesAreRespected() {
        ApplicationModules.of(PlanPlayTogetherApplication.class).verify();
    }
}
