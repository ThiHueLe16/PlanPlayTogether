package com.planplaytogether.common.security;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.ApiTestSupport;
import org.junit.jupiter.api.Test;

/** Outside dev only {@code health} and {@code info} are exposed; the module structure ({@code modulith}) is not. */
class ActuatorExposureIT extends ApiTestSupport {

    @Test
    void healthIsPublicAndTheModuleStructureIsNotExposed() throws Exception {
        mvc.perform(get("/actuator/health")).andExpect(status().isOk());
        getAs(newUser(), "/actuator/modulith").andExpect(status().isNotFound());
        mvc.perform(get("/actuator/modulith")).andExpect(status().isUnauthorized());
    }
}
