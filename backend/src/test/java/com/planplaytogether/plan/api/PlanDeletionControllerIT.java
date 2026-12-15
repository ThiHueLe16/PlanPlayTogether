package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class PlanDeletionControllerIT extends ApiTestSupport {

    @Test
    void previewWithoutOtherModulesIsAllZero() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);

        getAs(owner, "/api/v1/plans/" + planId + "/deletion-preview")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.eventCount").value(0))
                .andExpect(jsonPath("$.photoCount").value(0))
                .andExpect(jsonPath("$.expenseCount").value(0))
                .andExpect(jsonPath("$.messageCount").value(0))
                .andExpect(jsonPath("$.openBalances", hasSize(0)));
    }

    @Test
    void previewAndDeleteAreOwnerOnly() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner, "Alps");
        join(owner, planId, member);

        expectError(getAs(member, "/api/v1/plans/" + planId + "/deletion-preview"), 403, "FORBIDDEN");
        expectError(getAs(newUser(), "/api/v1/plans/" + planId + "/deletion-preview"), 403, "NOT_PLAN_MEMBER");
        expectError(deletePlan(member, planId, "Alps"), 403, "FORBIDDEN");
        expectError(deletePlan(newUser(), planId, "Alps"), 403, "NOT_PLAN_MEMBER");
        expectError(deletePlan(owner, UUID.randomUUID(), "Alps"), 404, "PLAN_NOT_FOUND");
    }

    @Test
    void deleteNeedsTheExactTitle() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner, "Munich Weekend");

        expectFieldError(deleteWithBody(owner, planId, "{}"), "confirmTitle");
        expectError(deletePlan(owner, planId, "munich weekend"), 422, "CONFIRMATION_MISMATCH");
        expectError(deletePlan(owner, planId, "Munich"), 422, "CONFIRMATION_MISMATCH");
        getAs(owner, "/api/v1/plans/" + planId).andExpect(status().isOk());

        deletePlan(owner, planId, "  Munich Weekend ").andExpect(status().isOk());
    }

    @Test
    void deletedPlanDisappearsForEveryoneAndIsListedForTheDeleter() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner, "Alps");
        join(owner, planId, member);
        CreatedInvite invite = createInvite(owner, planId, null);

        String body = deletePlan(owner, planId, "Alps")
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        Instant deletedAt = Instant.parse(JsonPath.read(body, "$.deletedAt"));
        Instant purgeAfter = Instant.parse(JsonPath.read(body, "$.purgeAfter"));
        assertThat(Duration.between(deletedAt, purgeAfter)).isEqualTo(Duration.ofDays(30));

        for (TestUser user : new TestUser[] {owner, member}) {
            expectError(getAs(user, "/api/v1/plans/" + planId), 404, "PLAN_NOT_FOUND");
            expectError(getAs(user, "/api/v1/plans/" + planId + "/members"), 404, "PLAN_NOT_FOUND");
            getAs(user, "/api/v1/plans").andExpect(jsonPath("$.items", hasSize(0)));
        }
        expectError(getAs(newUser(), "/api/v1/invites/" + invite.token()), 404, "INVITE_NOT_FOUND");
        expectError(deletePlan(owner, planId, "Alps"), 404, "PLAN_NOT_FOUND");

        getAs(owner, "/api/v1/plans/deleted")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].id").value(planId.toString()))
                .andExpect(jsonPath("$[0].title").value("Alps"))
                .andExpect(jsonPath("$[0].deletedAt").value(deletedAt.toString()))
                .andExpect(jsonPath("$[0].purgeAfter").value(purgeAfter.toString()));
        getAs(member, "/api/v1/plans/deleted").andExpect(jsonPath("$", hasSize(0)));
    }

    @Test
    void ownerRestoresAndEveryoneIsBack() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner, "Alps");
        join(owner, planId, member);
        deletePlan(owner, planId, "Alps").andExpect(status().isOk());

        expectError(postAs(member, "/api/v1/plans/" + planId + "/restore", null), 404, "PLAN_NOT_FOUND");
        expectError(postAs(newUser(), "/api/v1/plans/" + planId + "/restore", null), 404, "PLAN_NOT_FOUND");

        postAs(owner, "/api/v1/plans/" + planId + "/restore", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(planId.toString()))
                .andExpect(jsonPath("$.myRole").value("OWNER"));
        postAs(owner, "/api/v1/plans/" + planId + "/restore", null)   // a retried restore is fine
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.myRole").value("OWNER"));

        getAs(member, "/api/v1/plans/" + planId).andExpect(jsonPath("$.myRole").value("MEMBER"));
        getAs(owner, "/api/v1/plans/deleted").andExpect(jsonPath("$", hasSize(0)));
        assertThat(jdbc.queryForObject(
                "SELECT deleted_at IS NULL AND deleted_by IS NULL AND purge_after IS NULL FROM plans WHERE id = ?",
                Boolean.class, planId)).isTrue();
    }

    @Test
    void lastLeaverCanRestoreAndBecomesOwner() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner, "Alps");
        join(owner, planId, member);
        postAs(owner, "/api/v1/plans/" + planId + "/transfer-ownership",
                "{\"newOwnerId\":\"" + member.id() + "\"}").andExpect(status().isNoContent());
        postAs(owner, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        postAs(member, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        getAs(member, "/api/v1/plans/deleted").andExpect(jsonPath("$[0].id").value(planId.toString()));
        expectError(postAs(owner, "/api/v1/plans/" + planId + "/restore", null), 404, "PLAN_NOT_FOUND");

        postAs(member, "/api/v1/plans/" + planId + "/restore", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.myRole").value("OWNER"));
        getAs(member, "/api/v1/plans/" + planId + "/members")
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].user.id").value(member.id().toString()))
                .andExpect(jsonPath("$[0].status").value("ACTIVE"));
        expectError(getAs(owner, "/api/v1/plans/" + planId), 403, "NOT_PLAN_MEMBER");
    }

    @Test
    void restoreAfterTheWindowIsGone() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner, "Alps");
        deletePlan(owner, planId, "Alps").andExpect(status().isOk());
        jdbc.update("UPDATE plans SET purge_after = now() - interval '1 minute' WHERE id = ?", planId);

        expectError(postAs(owner, "/api/v1/plans/" + planId + "/restore", null), 410, "PLAN_PURGED");
        getAs(owner, "/api/v1/plans/deleted").andExpect(jsonPath("$", hasSize(0)));
    }

    @Test
    void restoreOfANonDeletedPlanByAStrangerIsNotAllowed() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);

        expectError(postAs(newUser(), "/api/v1/plans/" + planId + "/restore", null), 403, "NOT_PLAN_MEMBER");
        expectError(postAs(owner, "/api/v1/plans/" + UUID.randomUUID() + "/restore", null), 404, "PLAN_NOT_FOUND");
    }
}
