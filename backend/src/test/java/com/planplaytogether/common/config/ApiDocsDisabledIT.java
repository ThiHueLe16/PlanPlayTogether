package com.planplaytogether.common.config;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.TestcontainersConfiguration;
import com.planplaytogether.common.security.AccessTokenService;
import com.planplaytogether.user.UserAccounts;
import java.util.UUID;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;

/**
 * With API docs off (the base configuration, i.e. prod/staging) the springdoc endpoints are neither public nor
 * served: anonymous → 401, signed in → 404.
 */
@Tag("integration")
@SpringBootTest(properties = {"springdoc.api-docs.enabled=false", "springdoc.swagger-ui.enabled=false"})
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
class ApiDocsDisabledIT {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private UserAccounts userAccounts;

    @Autowired
    private AccessTokenService accessTokens;

    @Test
    void apiDocsAreNotPublic() throws Exception {
        mvc.perform(get("/v3/api-docs")).andExpect(status().isUnauthorized());
        mvc.perform(get("/swagger-ui/index.html")).andExpect(status().isUnauthorized());
    }

    @Test
    void apiDocsAreNotServed() throws Exception {
        UUID userId = userAccounts.provisionByEmail("user-" + UUID.randomUUID() + "@example.com").profile().id();
        String token = accessTokens.issue(userId).token();

        mvc.perform(get("/v3/api-docs").header("Authorization", "Bearer " + token))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"));
    }
}
