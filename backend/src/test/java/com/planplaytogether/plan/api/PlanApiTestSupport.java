package com.planplaytogether.plan.api;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.TestcontainersConfiguration;
import com.planplaytogether.common.security.AccessTokenService;
import com.planplaytogether.user.UserAccounts;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Tag;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/**
 * Shared setup for the plan-module integration tests (one cached Spring context): users are signed in directly via
 * {@link UserAccounts} + {@link AccessTokenService}; helpers create plans and invites through the API.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
abstract class PlanApiTestSupport {

    @Autowired
    protected MockMvc mvc;

    @Autowired
    protected JdbcTemplate jdbc;

    @Autowired
    private UserAccounts userAccounts;

    @Autowired
    private AccessTokenService accessTokens;

    protected record TestUser(UUID id, String token) {
    }

    protected record CreatedInvite(UUID id, String token, String joinCode) {
    }

    protected TestUser newUser() {
        UUID id = userAccounts.provisionByEmail("user-" + UUID.randomUUID() + "@example.com").profile().id();
        jdbc.update("UPDATE users SET display_name = ? WHERE id = ?", "User " + id.toString().substring(0, 8), id);
        return new TestUser(id, accessTokens.issue(id).token());
    }

    protected UUID createPlan(TestUser owner) throws Exception {
        return createPlan(owner, "Munich Weekend");
    }

    protected UUID createPlan(TestUser owner, String title) throws Exception {
        String body = postAs(owner, "/api/v1/plans", """
                {"title":"%s","destination":"Munich","startDate":"2026-12-12","endDate":"2026-12-14","currency":"EUR"}
                """.formatted(title))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }

    protected CreatedInvite createInvite(TestUser creator, UUID planId, Integer maxUses) throws Exception {
        String json = maxUses == null ? "{\"expiresInHours\":72}"
                : "{\"expiresInHours\":72,\"maxUses\":" + maxUses + "}";
        String body = postAs(creator, "/api/v1/plans/" + planId + "/invites", json)
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String url = JsonPath.read(body, "$.url");
        return new CreatedInvite(UUID.fromString(JsonPath.read(body, "$.inviteId")),
                url.substring(url.lastIndexOf('/') + 1), JsonPath.read(body, "$.joinCode"));
    }

    /** Owner invites, the user accepts: the user becomes an ACTIVE MEMBER. */
    protected void join(TestUser owner, UUID planId, TestUser user) throws Exception {
        CreatedInvite invite = createInvite(owner, planId, null);
        postAs(user, "/api/v1/invites/" + invite.token() + "/accept", null).andExpect(status().isOk());
    }

    protected ResultActions getAs(TestUser user, String url) throws Exception {
        return mvc.perform(get(url).header("Authorization", "Bearer " + user.token()));
    }

    protected ResultActions postAs(TestUser user, String url, String json) throws Exception {
        var request = post(url).header("Authorization", "Bearer " + user.token());
        if (json != null) {
            request.contentType(MediaType.APPLICATION_JSON).content(json);
        }
        return mvc.perform(request);
    }

    protected ResultActions patchAs(TestUser user, String url, String json) throws Exception {
        return mvc.perform(patch(url).header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json));
    }

    protected ResultActions deleteAs(TestUser user, String url) throws Exception {
        return mvc.perform(delete(url).header("Authorization", "Bearer " + user.token()));
    }

    protected ResultActions deletePlan(TestUser user, UUID planId, String confirmTitle) throws Exception {
        return deleteWithBody(user, planId, "{\"confirmTitle\":\"" + confirmTitle + "\"}");
    }

    protected ResultActions deleteWithBody(TestUser user, UUID planId, String json) throws Exception {
        return mvc.perform(delete("/api/v1/plans/" + planId).header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json));
    }

        protected static void expectError(ResultActions result, int status, String code) throws Exception {
        result.andExpect(status().is(status)).andExpect(jsonPath("$.code").value(code));
    }

    protected static void expectFieldError(ResultActions result, String field) throws Exception {
        result.andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.details.fieldErrors[0].field").value(field));
    }

    protected static <T> List<T> inParallel(List<Callable<T>> calls) throws Exception {
        CountDownLatch start = new CountDownLatch(1);
        try (ExecutorService pool = Executors.newFixedThreadPool(calls.size())) {
            List<Future<T>> futures = new ArrayList<>();
            for (Callable<T> call : calls) {
                futures.add(pool.submit(() -> {
                    start.await();
                    return call.call();
                }));
            }
            start.countDown();
            List<T> results = new ArrayList<>();
            for (Future<T> future : futures) {
                results.add(future.get(30, TimeUnit.SECONDS));
            }
            return results;
        }
    }
}
