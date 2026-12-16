package com.planplaytogether.plan.api;

import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.ApiTestSupport;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class PeopleControllerIT extends ApiTestSupport {

    @Test
    void coMembersSeeTheSummaryAndPaymentNoteButNoContactDetails() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        patchAs(b, "/api/v1/users/me", "{\"paymentNote\":\"PayPal: b@example.com\",\"bio\":\"hi\"}")
                .andExpect(status().isOk());

        getAs(a, "/api/v1/users/" + b.id())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(b.id().toString()))
                .andExpect(jsonPath("$.displayName").isNotEmpty())
                .andExpect(jsonPath("$.isFormerMember").value(false))
                .andExpect(jsonPath("$.paymentNote").value("PayPal: b@example.com"))
                .andExpect(jsonPath("$.email").doesNotExist())
                .andExpect(jsonPath("$.phone").doesNotExist())
                .andExpect(jsonPath("$.bio").doesNotExist());
        getAs(b, "/api/v1/users/" + a.id()).andExpect(status().isOk())
                .andExpect(jsonPath("$.paymentNote").doesNotExist());
    }

    @Test
    void youCanAlwaysSeeYourself() throws Exception {
        TestUser a = newUser();
        getAs(a, "/api/v1/users/" + a.id()).andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(a.id().toString()));
    }

    @Test
    void strangersFormerMembersAndDeletedPlansLookLikeUnknownUsers() throws Exception {
        TestUser a = newUser();
        TestUser stranger = newUser();
        expectError(getAs(a, "/api/v1/users/" + stranger.id()), 404, "USER_NOT_FOUND");
        expectError(getAs(a, "/api/v1/users/" + UUID.randomUUID()), 404, "USER_NOT_FOUND");

        TestUser leaver = newUser();
        UUID planId = createPlan(a);
        join(a, planId, leaver);
        getAs(a, "/api/v1/users/" + leaver.id()).andExpect(status().isOk());
        postAs(leaver, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        expectError(getAs(a, "/api/v1/users/" + leaver.id()), 404, "USER_NOT_FOUND");
        expectError(getAs(leaver, "/api/v1/users/" + a.id()), 404, "USER_NOT_FOUND");

        TestUser c = newUser();
        UUID doomed = createPlan(a, "Doomed trip");
        join(a, doomed, c);
        deletePlan(a, doomed, "Doomed trip").andExpect(status().isOk());
        expectError(getAs(a, "/api/v1/users/" + c.id()), 404, "USER_NOT_FOUND");
    }

    @Test
    void removedMembersAreHiddenBothWays() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + b.id()).andExpect(status().isNoContent());

        expectError(getAs(owner, "/api/v1/users/" + b.id()), 404, "USER_NOT_FOUND");
        expectError(getAs(b, "/api/v1/users/" + owner.id()), 404, "USER_NOT_FOUND");
    }

    @Test
    void oneActiveSharedPlanIsEnoughAndRestoringBringsVisibilityBack() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID deleted = createPlan(a, "Old trip");
        join(a, deleted, b);
        UUID active = createPlan(a, "New trip");
        join(a, active, b);
        deletePlan(a, deleted, "Old trip").andExpect(status().isOk());
        getAs(a, "/api/v1/users/" + b.id()).andExpect(status().isOk());

        deletePlan(a, active, "New trip").andExpect(status().isOk());
        expectError(getAs(a, "/api/v1/users/" + b.id()), 404, "USER_NOT_FOUND");
        postAs(a, "/api/v1/plans/" + active + "/restore", null).andExpect(status().isOk());
        getAs(a, "/api/v1/users/" + b.id()).andExpect(status().isOk());
    }

    @Test
    void anIncompleteProfileHasNoNameFields() throws Exception {
        TestUser a = newUser();
        TestUser fresh = newUser();
        jdbc.update("UPDATE users SET display_name = NULL, handle = NULL WHERE id = ?", fresh.id());
        UUID planId = createPlan(a);
        join(a, planId, fresh);

        getAs(a, "/api/v1/users/" + fresh.id())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.handle").doesNotExist())
                .andExpect(jsonPath("$.displayName").doesNotExist());
    }

    @Test
    void requiresSignIn() throws Exception {
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .get("/api/v1/users/" + UUID.randomUUID()))
                .andExpect(status().isUnauthorized());
    }

    @Test
    void literalRoutesStillWinAndBadIdsAreRefused() throws Exception {
        TestUser a = newUser();
        getAs(a, "/api/v1/users/me").andExpect(status().isOk()).andExpect(jsonPath("$.profileComplete").exists());
        getAs(a, "/api/v1/users/handle-availability?handle=someone_new").andExpect(status().isOk());
        expectError(getAs(a, "/api/v1/users/not-a-uuid"), 400, "VALIDATION_FAILED");
    }
}
