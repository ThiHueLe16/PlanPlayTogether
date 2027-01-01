package com.planplaytogether;

import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.Base64;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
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
 * Shared setup for the API integration tests (one cached Spring context): users are signed in directly via
 * {@link UserAccounts} + {@link AccessTokenService}; helpers create plans and invites through the API.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
public abstract class ApiTestSupport {

    @Autowired
    protected MockMvc mvc;

    @Autowired
    protected JdbcTemplate jdbc;

    @Autowired
    private UserAccounts userAccounts;

    @Autowired
    private AccessTokenService accessTokens;

    protected static final HttpClient HTTP = HttpClient.newHttpClient();
    /** A 1×1 transparent PNG. */
    protected static final byte[] PNG = Base64.getDecoder().decode(
            "iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==");

    protected record TestUser(UUID id, String token) {
    }

    protected record CreatedInvite(UUID id, String token, String joinCode) {
    }

    /** Someone who can't sign in (a guest), for helpers that only need the id. */
    protected static TestUser withoutToken(UUID id) {
        return new TestUser(id, null);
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
        String body = createPlanRequest(owner, """
                {"title":"%s","destination":"Munich","startDate":"2026-12-12","endDate":"2026-12-14","currency":"EUR"}
                """.formatted(title))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }

    /** {@code POST /plans} (idem) with a fresh {@code Idempotency-Key}. */
    protected ResultActions createPlanRequest(TestUser user, String json) throws Exception {
        return createPlanRequest(user, json, UUID.randomUUID().toString());
    }

    /** {@code POST /plans} with the given key, or none when {@code idempotencyKey} is {@code null}. */
    protected ResultActions createPlanRequest(TestUser user, String json, String idempotencyKey) throws Exception {
        var request = post("/api/v1/plans").header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json);
        if (idempotencyKey != null) {
            request.header("Idempotency-Key", idempotencyKey);
        }
        return mvc.perform(request);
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

    /** Requests an upload, PUTs {@code bytes} to the pre-signed URL; @return the PENDING media id. */
    protected UUID uploadOnly(TestUser user, String kind, byte[] bytes) throws Exception {
        String ticket = postAs(user, "/api/v1/media/uploads", """
                {"kind":"%s","contentType":"image/png","sizeBytes":%d}""".formatted(kind, bytes.length))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        HttpResponse<String> put = HTTP.send(HttpRequest.newBuilder(URI.create(JsonPath.read(ticket, "$.uploadUrl")))
                .header("Content-Type", "image/png")
                .PUT(HttpRequest.BodyPublishers.ofByteArray(bytes)).build(), HttpResponse.BodyHandlers.ofString());
        if (put.statusCode() != 200) {
            throw new IllegalStateException("upload failed: " + put.statusCode() + " " + put.body());
        }
        return UUID.fromString(JsonPath.read(ticket, "$.mediaId"));
    }

    /** A complete (READY) upload of {@code kind} by {@code user}. */
    protected UUID upload(TestUser user, String kind) throws Exception {
        UUID mediaId = uploadOnly(user, kind, PNG);
        postAs(user, "/api/v1/media/" + mediaId + "/complete", null).andExpect(status().isOk());
        return mediaId;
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

    protected ResultActions putAs(TestUser user, String url, String json) throws Exception {
        return mvc.perform(put(url).header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json));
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
