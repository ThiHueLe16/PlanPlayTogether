package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import org.junit.jupiter.api.Test;

class PlanMemberControllerIT extends ApiTestSupport {

    @Test
    void listsActiveMembersAndOptionallyFormerOnes() throws Exception {
        TestUser owner = newUser();
        TestUser stays = newUser();
        TestUser leaves = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, stays);
        join(owner, planId, leaves);
        postAs(leaves, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        getAs(stays, "/api/v1/plans/" + planId + "/members")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(2)))
                .andExpect(jsonPath("$[*].user.id").value(containsInAnyOrder(owner.id().toString(), stays.id().toString())))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].role", owner.id()).value("OWNER"))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].role", stays.id()).value("MEMBER"))
                .andExpect(jsonPath("$[0].leftAt").doesNotExist())
                .andExpect(jsonPath("$[0].user.isFormerMember").value(false));

        getAs(stays, "/api/v1/plans/" + planId + "/members?includeFormer=true")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(3)))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].status", leaves.id()).value("LEFT"))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].user.isFormerMember", leaves.id()).value(true))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].leftAt", leaves.id()).isNotEmpty());
    }

    @Test
    void nonMembersAndFormerMembersCannotListMembers() throws Exception {
        TestUser owner = newUser();
        TestUser left = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, left);
        postAs(left, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        expectError(getAs(newUser(), "/api/v1/plans/" + planId + "/members"), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(left, "/api/v1/plans/" + planId + "/members"), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(owner, "/api/v1/plans/" + UUID.randomUUID() + "/members"), 404, "PLAN_NOT_FOUND");
    }

    @Test
    void ownerMustTransferBeforeLeavingWhileOthersRemain() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);

        expectError(postAs(owner, "/api/v1/plans/" + planId + "/leave", null), 409, "OWNER_MUST_TRANSFER");

        postAs(owner, "/api/v1/plans/" + planId + "/transfer-ownership",
                "{\"newOwnerId\":\"" + member.id() + "\"}").andExpect(status().isNoContent());
        getAs(member, "/api/v1/plans/" + planId).andExpect(jsonPath("$.myRole").value("OWNER"));
        getAs(owner, "/api/v1/plans/" + planId).andExpect(jsonPath("$.myRole").value("MEMBER"));

        postAs(owner, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        expectError(getAs(owner, "/api/v1/plans/" + planId), 403, "NOT_PLAN_MEMBER");
        getAs(member, "/api/v1/plans/" + planId).andExpect(status().isOk());
    }

    @Test
    void lastMemberLeavingSoftDeletesThePlan() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);

        postAs(owner, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        assertThat(jdbc.queryForObject("SELECT deleted_at IS NOT NULL FROM plans WHERE id = ?", Boolean.class, planId))
                .isTrue();
        assertThat(jdbc.queryForObject("SELECT purge_after > deleted_at FROM plans WHERE id = ?", Boolean.class, planId))
                .isTrue();
        expectError(getAs(owner, "/api/v1/plans/" + planId), 404, "PLAN_NOT_FOUND");
        getAs(owner, "/api/v1/plans").andExpect(jsonPath("$.items[?(@.id == '%s')]", planId).isEmpty());
    }

    @Test
    void lastTwoMembersLeavingAtOnceLeaveNoActiveMemberAndDeleteThePlan() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        postAs(owner, "/api/v1/plans/" + planId + "/transfer-ownership",
                "{\"newOwnerId\":\"" + member.id() + "\"}").andExpect(status().isNoContent());

        // The (former) owner, now MEMBER, and the new OWNER — who may only leave once alone — leave concurrently.
        List<Callable<Integer>> calls = List.of(
                () -> postAs(owner, "/api/v1/plans/" + planId + "/leave", null).andReturn().getResponse().getStatus(),
                () -> postAs(member, "/api/v1/plans/" + planId + "/leave", null).andReturn().getResponse().getStatus());
        List<Integer> statuses = inParallel(calls);

        long active = jdbc.queryForObject("SELECT count(*) FROM plan_members WHERE plan_id = ? AND status = 'ACTIVE'",
                Long.class, planId);
        Boolean deleted = jdbc.queryForObject("SELECT deleted_at IS NOT NULL FROM plans WHERE id = ?", Boolean.class,
                planId);
        if (statuses.equals(List.of(204, 204))) {
            assertThat(active).isZero();
            assertThat(deleted).isTrue();
        } else {
            // The owner's leave was serialized before the member's: it must have seen another active member.
            assertThat(statuses).containsExactlyInAnyOrder(204, 409);
            assertThat(active).isEqualTo(1);
            assertThat(deleted).isFalse();
        }
    }

    @Test
    void ownerRemovesMember() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);

        deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + member.id()).andExpect(status().isNoContent());

        expectError(getAs(member, "/api/v1/plans/" + planId), 403, "NOT_PLAN_MEMBER");
        getAs(owner, "/api/v1/plans/" + planId + "/members?includeFormer=true")
                .andExpect(jsonPath("$[?(@.user.id == '%s')].status", member.id()).value("REMOVED"));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM plan_members WHERE plan_id = ?", Long.class, planId))
                .isEqualTo(2);   // rows are never deleted

        expectError(deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + member.id()), 404, "USER_NOT_FOUND");
    }

    @Test
    void removeRules() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        TestUser other = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        join(owner, planId, other);

        expectError(deleteAs(member, "/api/v1/plans/" + planId + "/members/" + other.id()), 403, "FORBIDDEN");
        expectError(deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + owner.id()), 403, "FORBIDDEN");
        expectError(deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + newUser().id()), 404, "USER_NOT_FOUND");
        expectError(deleteAs(newUser(), "/api/v1/plans/" + planId + "/members/" + member.id()), 403,
                "NOT_PLAN_MEMBER");
    }

    @Test
    void transferOwnershipRules() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        TestUser left = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        join(owner, planId, left);
        postAs(left, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        String url = "/api/v1/plans/" + planId + "/transfer-ownership";

        expectFieldError(postAs(owner, url, "{}"), "newOwnerId");
        expectFieldError(postAs(owner, url, "{\"newOwnerId\":\"" + owner.id() + "\"}"), "newOwnerId");
        expectFieldError(postAs(owner, url, "{\"newOwnerId\":\"" + left.id() + "\"}"), "newOwnerId");
        expectFieldError(postAs(owner, url, "{\"newOwnerId\":\"" + newUser().id() + "\"}"), "newOwnerId");
        expectError(postAs(member, url, "{\"newOwnerId\":\"" + member.id() + "\"}"), 403, "FORBIDDEN");
        expectError(postAs(newUser(), url, "{\"newOwnerId\":\"" + member.id() + "\"}"), 403, "NOT_PLAN_MEMBER");

        assertThat(jdbc.queryForObject(
                "SELECT count(*) FROM plan_members WHERE plan_id = ? AND role = 'OWNER' AND status = 'ACTIVE'",
                Long.class, planId)).isEqualTo(1);
    }

    @Test
    void requiresAuthentication() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        expectError(mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                .get("/api/v1/plans/" + planId + "/members")), 401, "UNAUTHENTICATED");
    }
}
