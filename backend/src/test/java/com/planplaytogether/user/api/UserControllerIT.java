package com.planplaytogether.user.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.patch;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.TestcontainersConfiguration;
import com.planplaytogether.common.security.AccessTokenService;
import com.planplaytogether.user.UserAccounts;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/**
 * {@code PATCH /users/me} and {@code GET /users/handle-availability} (contract §4) against real PostgreSQL.
 * Users are signed in directly through {@link UserAccounts} + {@link AccessTokenService} (the OTP flow itself is
 * covered by AuthControllerIT). Handles are random per test.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
class UserControllerIT {

    @Autowired
    private MockMvc mvc;

    @Autowired
    private UserAccounts userAccounts;

    @Autowired
    private AccessTokenService accessTokens;

    // ---------------------------------------------------------------- PATCH /users/me

    @Test
    void settingHandleAndDisplayNameCompletesTheProfile() throws Exception {
        String token = newUser();
        String handle = uniqueHandle();

        patchMe(token, "{\"handle\":\"  " + handle.toUpperCase() + " \",\"displayName\":\"  Anna Schmidt \"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.handle").value(handle))
                .andExpect(jsonPath("$.displayName").value("Anna Schmidt"))
                .andExpect(jsonPath("$.profileComplete").value(true));

        mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer " + token))
                .andExpect(jsonPath("$.handle").value(handle));
    }

    @Test
    void absentFieldsStayAndExplicitNullClears() throws Exception {
        String token = newUser();
        patchMe(token, "{\"bio\":\"Loves ramen\",\"paymentNote\":\"PayPal: anna@x\"}")
                .andExpect(status().isOk());

        patchMe(token, "{\"displayName\":\"Anna\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.bio").value("Loves ramen"))
                .andExpect(jsonPath("$.paymentNote").value("PayPal: anna@x"));

        patchMe(token, "{\"bio\":null,\"paymentNote\":\"   \"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.bio").doesNotExist())
                .andExpect(jsonPath("$.paymentNote").doesNotExist())
                .andExpect(jsonPath("$.displayName").value("Anna"));
    }

    @Test
    void requiredFieldsCannotBeClearedOrBlank() throws Exception {
        String token = newUser();
        expectFieldError(patchMe(token, "{\"handle\":null}"), "handle");
        expectFieldError(patchMe(token, "{\"displayName\":null}"), "displayName");
        expectFieldError(patchMe(token, "{\"displayName\":\"   \"}"), "displayName");
        expectFieldError(patchMe(token, "{\"displayName\":\"" + "x".repeat(61) + "\"}"), "displayName");
        expectFieldError(patchMe(token, "{\"handle\":\"no spaces\"}"), "handle");
        expectFieldError(patchMe(token, "{\"handle\":\"ab\"}"), "handle");
    }

    @Test
    void lengthsCountCodePointsAfterTrimming() throws Exception {
        String token = newUser();
        expectFieldError(patchMe(token, "{\"bio\":\"" + "x".repeat(281) + "\"}"), "bio");
        expectFieldError(patchMe(token, "{\"paymentNote\":\"" + "x".repeat(201) + "\"}"), "paymentNote");

        // 60 emoji = 60 code points (120 UTF-16 units) is a valid display name, like VARCHAR(60) in PostgreSQL.
        String sixtyEmoji = "🍜".repeat(60);
        patchMe(token, "{\"displayName\":\"" + sixtyEmoji + "\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.displayName").value(sixtyEmoji));
        // Surrounding whitespace does not count against the limit.
        patchMe(token, "{\"bio\":\"   " + "x".repeat(280) + "   \"}").andExpect(status().isOk());
    }

    @Test
    void controlAndFormatCharactersAreRejected() throws Exception {
        String token = newUser();
        expectFieldError(patchMe(token, "{\"bio\":\"a\\u0000b\"}"), "bio");
        expectFieldError(patchMe(token, "{\"displayName\":\"Anna\\u202Eevil\"}"), "displayName");
        expectFieldError(patchMe(token, "{\"displayName\":\"An\\u200Bna\"}"), "displayName");
        expectFieldError(patchMe(token, "{\"displayName\":\"Anna\\nSchmidt\"}"), "displayName");

        patchMe(token, "{\"bio\":\"line one\\nline two\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.bio").value("line one\nline two"));
    }

    @Test
    void handleTakenCaseInsensitivelyIsConflict() throws Exception {
        String handle = uniqueHandle();
        String anna = newUser();
        String ben = newUser();
        patchMe(anna, "{\"handle\":\"" + handle + "\"}").andExpect(status().isOk());

        patchMe(ben, "{\"handle\":\"" + handle.toUpperCase() + "\"}")
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("HANDLE_TAKEN"))
                .andExpect(jsonPath("$.details.handle").value(handle));

        // Re-sending your own handle is not a conflict.
        patchMe(anna, "{\"handle\":\"" + handle + "\"}").andExpect(status().isOk());
    }

    @Test
    void twoUsersClaimingOneHandleAtOnceGetOneWinner() throws Exception {
        String handle = uniqueHandle();
        List<String> tokens = List.of(newUser(), newUser(), newUser(), newUser());

        CountDownLatch start = new CountDownLatch(1);
        List<Integer> statuses = new ArrayList<>();
        try (ExecutorService pool = Executors.newFixedThreadPool(tokens.size())) {
            List<Future<Integer>> futures = new ArrayList<>();
            for (String token : tokens) {
                futures.add(pool.submit(() -> {
                    start.await();
                    return patchMe(token, "{\"handle\":\"" + handle + "\"}").andReturn().getResponse().getStatus();
                }));
            }
            start.countDown();
            for (Future<Integer> future : futures) {
                statuses.add(future.get(30, TimeUnit.SECONDS));
            }
        }

        assertThat(statuses).filteredOn(s -> s == 200).hasSize(1);
        assertThat(statuses).filteredOn(s -> s == 409).hasSize(3);
    }

    @Test
    void avatarCanBeClearedWhenThereIsNone() throws Exception {
        String token = newUser();
        patchMe(token, "{\"avatarMediaId\":null}").andExpect(status().isOk());
        // Unknown ids: MediaControllerIT covers the attach rules.
        patchMe(token, "{\"avatarMediaId\":\"" + UUID.randomUUID() + "\"}")
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("MEDIA_NOT_FOUND"));
    }

    @Test
    void malformedBodyIsValidationFailed() throws Exception {
        patchMe(newUser(), "{\"handle\":")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));
    }

    @Test
    void profileEndpointsNeedAToken() throws Exception {
        mvc.perform(patch("/api/v1/users/me").contentType(MediaType.APPLICATION_JSON).content("{}"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
        mvc.perform(get("/api/v1/users/handle-availability").param("handle", "anna_s"))
                .andExpect(status().isUnauthorized());
    }

    // ---------------------------------------------------------------- GET /users/handle-availability

    @Test
    void handleAvailability() throws Exception {
        String handle = uniqueHandle();
        String anna = newUser();
        String ben = newUser();

        availability(ben, handle.toUpperCase())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.handle").value(handle))
                .andExpect(jsonPath("$.available").value(true));

        patchMe(anna, "{\"handle\":\"" + handle + "\"}").andExpect(status().isOk());

        availability(ben, handle).andExpect(jsonPath("$.available").value(false));
        availability(anna, handle).andExpect(jsonPath("$.available").value(true));   // your own handle
    }

    @Test
    void handleAvailabilityValidatesTheHandle() throws Exception {
        String token = newUser();
        expectFieldError(availability(token, "a!"), "handle");
        expectFieldError(mvc.perform(get("/api/v1/users/handle-availability")
                .header("Authorization", "Bearer " + token)), "handle");
    }

    // ---------------------------------------------------------------- API docs (enabled in the test profile)

    @Test
    void apiDocsArePublicInTheTestProfile() throws Exception {
        mvc.perform(get("/v3/api-docs"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.paths['/api/v1/users/me']").exists());
    }

    // ---------------------------------------------------------------- helpers

    private String newUser() {
        UUID userId = userAccounts.provisionByEmail("user-" + UUID.randomUUID() + "@example.com").profile().id();
        return accessTokens.issue(userId).token();
    }

    private static String uniqueHandle() {
        return "h_" + UUID.randomUUID().toString().replace("-", "").substring(0, 12);
    }

    private ResultActions patchMe(String token, String json) throws Exception {
        return mvc.perform(patch("/api/v1/users/me").header("Authorization", "Bearer " + token)
                .contentType(MediaType.APPLICATION_JSON).content(json));
    }

    private ResultActions availability(String token, String handle) throws Exception {
        return mvc.perform(get("/api/v1/users/handle-availability").header("Authorization", "Bearer " + token)
                .param("handle", handle));
    }

    private static void expectFieldError(ResultActions result, String field) throws Exception {
        result.andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.details.fieldErrors[0].field").value(field));
    }
}
