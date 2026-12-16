package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.matchesPattern;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import org.junit.jupiter.api.Test;

class InviteControllerIT extends ApiTestSupport {

    @Test
    void createReturnsUrlWithTokenAndJoinCode() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);

        postAs(owner, "/api/v1/plans/" + planId + "/invites", "{\"expiresInHours\":48,\"maxUses\":5}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.inviteId").isNotEmpty())
                .andExpect(jsonPath("$.url").value(matchesPattern("https://ppt\\.app/i/[A-Za-z0-9_-]{20,}")))
                .andExpect(jsonPath("$.joinCode").value(matchesPattern("[A-HJ-NP-Z2-9]{8}")))
                .andExpect(jsonPath("$.expiresAt").isNotEmpty())
                .andExpect(jsonPath("$.maxUses").value(5));

        postAs(owner, "/api/v1/plans/" + planId + "/invites", "{\"expiresInHours\":1}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.maxUses").doesNotExist());
    }

    @Test
    void createValidatesInput() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String url = "/api/v1/plans/" + planId + "/invites";

        expectFieldError(postAs(owner, url, "{}"), "expiresInHours");
        expectFieldError(postAs(owner, url, "{\"expiresInHours\":0}"), "expiresInHours");
        expectFieldError(postAs(owner, url, "{\"expiresInHours\":721}"), "expiresInHours");
        expectFieldError(postAs(owner, url, "{\"expiresInHours\":1,\"maxUses\":0}"), "maxUses");
        expectFieldError(postAs(owner, url, "{\"expiresInHours\":1,\"maxUses\":1001}"), "maxUses");
    }

    @Test
    void anyActiveMemberCanInviteButNonMembersCannot() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);

        createInvite(member, planId, null);
        expectError(postAs(newUser(), "/api/v1/plans/" + planId + "/invites", "{\"expiresInHours\":1}"), 403,
                "NOT_PLAN_MEMBER");
        expectError(getAs(newUser(), "/api/v1/plans/" + planId + "/invites"), 403, "NOT_PLAN_MEMBER");
    }

    @Test
    void listShowsOnlyUsableInvitesWithoutTokens() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite usable = createInvite(owner, planId, 3);
        CreatedInvite revoked = createInvite(owner, planId, null);
        CreatedInvite expired = createInvite(owner, planId, null);
        CreatedInvite usedUp = createInvite(owner, planId, 1);
        deleteAs(owner, "/api/v1/plans/" + planId + "/invites/" + revoked.id()).andExpect(status().isNoContent());
        expire(expired);
        postAs(newUser(), "/api/v1/invites/" + usedUp.token() + "/accept", null).andExpect(status().isOk());

        getAs(owner, "/api/v1/plans/" + planId + "/invites")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$", hasSize(1)))
                .andExpect(jsonPath("$[0].inviteId").value(usable.id().toString()))
                .andExpect(jsonPath("$[0].joinCode").value(usable.joinCode()))
                .andExpect(jsonPath("$[0].useCount").value(0))
                .andExpect(jsonPath("$[0].maxUses").value(3))
                .andExpect(jsonPath("$[0].url").doesNotExist());
    }

    @Test
    void revokeRules() throws Exception {
        TestUser owner = newUser();
        TestUser creator = newUser();
        TestUser other = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, creator);
        join(owner, planId, other);
        CreatedInvite byCreator = createInvite(creator, planId, null);
        CreatedInvite revokedByOwner = createInvite(creator, planId, null);
        String base = "/api/v1/plans/" + planId + "/invites/";

        expectError(deleteAs(other, base + byCreator.id()), 403, "FORBIDDEN");
        deleteAs(creator, base + byCreator.id()).andExpect(status().isNoContent());
        deleteAs(creator, base + byCreator.id()).andExpect(status().isNoContent());   // twice is fine
        deleteAs(owner, base + revokedByOwner.id()).andExpect(status().isNoContent());
        expectError(deleteAs(owner, base + UUID.randomUUID()), 404, "INVITE_NOT_FOUND");

        UUID otherPlan = createPlan(owner, "Other");
        CreatedInvite foreign = createInvite(owner, otherPlan, null);
        expectError(deleteAs(owner, base + foreign.id()), 404, "INVITE_NOT_FOUND");

        expectError(postAs(newUser(), "/api/v1/invites/" + byCreator.token() + "/accept", null), 410,
                "INVITE_REVOKED");
        expectError(getAs(newUser(), "/api/v1/invites/" + byCreator.joinCode()), 410, "INVITE_REVOKED");
    }

    @Test
    void guessingUnknownCodesIsRateLimitedPerUser() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner, "Alps");
        CreatedInvite invite = createInvite(owner, planId, null);
        CreatedInvite revoked = createInvite(owner, planId, null);
        deleteAs(owner, "/api/v1/plans/" + planId + "/invites/" + revoked.id()).andExpect(status().isNoContent());
        CreatedInvite expired = createInvite(owner, planId, null);
        jdbc.update("UPDATE plan_invites SET expires_at = now() - interval '1 hour' WHERE id = ?", expired.id());
        UUID deletedPlan = createPlan(owner, "Gone");
        CreatedInvite ofDeletedPlan = createInvite(owner, deletedPlan, null);
        deletePlan(owner, deletedPlan, "Gone").andExpect(status().isOk());
        TestUser guesser = newUser();

        for (int i = 0; i < 25; i++) {   // real invites never count, also revoked, expired or of a deleted plan
            getAs(guesser, "/api/v1/invites/" + invite.joinCode()).andExpect(status().isOk());
            expectError(getAs(guesser, "/api/v1/invites/" + revoked.joinCode()), 410, "INVITE_REVOKED");
            expectError(getAs(guesser, "/api/v1/invites/" + expired.token()), 410, "INVITE_EXPIRED");
            expectError(getAs(guesser, "/api/v1/invites/" + ofDeletedPlan.joinCode()), 404, "INVITE_NOT_FOUND");
        }
        expectError(postAs(guesser, "/api/v1/invites/ZZZZZZZZ/accept", null), 404, "INVITE_NOT_FOUND");  // counts
        for (int i = 1; i < 20; i++) {
            String guess = i % 2 == 0 ? "ZZZZZZZ" + "ABCDEFGHJK".charAt(i / 2) : "no-such-token-" + i;   // code / token
            expectError(getAs(guesser, "/api/v1/invites/" + guess), 404, "INVITE_NOT_FOUND");
        }
        getAs(guesser, "/api/v1/invites/" + invite.joinCode())          // now even a real code is refused
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(result -> assertThat(Integer.parseInt(result.getResponse().getHeader("Retry-After")))
                        .isBetween(1, 3600));
        expectError(postAs(guesser, "/api/v1/invites/" + invite.token() + "/accept", null), 429, "RATE_LIMITED");

        postAs(newUser(), "/api/v1/invites/" + invite.joinCode() + "/accept", null)   // others are not affected
                .andExpect(status().isOk());
    }

    @Test
    void previewByTokenAndByJoinCode() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner, "Alps");
        CreatedInvite invite = createInvite(owner, planId, null);
        TestUser invitee = newUser();

        for (String key : List.of(invite.token(), invite.joinCode(), invite.joinCode().toLowerCase())) {
            getAs(invitee, "/api/v1/invites/" + key)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.planId").value(planId.toString()))
                    .andExpect(jsonPath("$.planTitle").value("Alps"))
                    .andExpect(jsonPath("$.destination").value("Munich"))
                    .andExpect(jsonPath("$.startDate").value("2026-12-12"))
                    .andExpect(jsonPath("$.endDate").value("2026-12-14"))
                    .andExpect(jsonPath("$.inviter.id").value(owner.id().toString()))
                    .andExpect(jsonPath("$.inviter.isFormerMember").value(false))
                    .andExpect(jsonPath("$.memberCount").value(1))
                    .andExpect(jsonPath("$.alreadyMember").value(false));
        }
        getAs(owner, "/api/v1/invites/" + invite.token()).andExpect(jsonPath("$.alreadyMember").value(true));

        expectError(getAs(invitee, "/api/v1/invites/NOPE2345"), 404, "INVITE_NOT_FOUND");
        expectError(getAs(invitee, "/api/v1/invites/not-a-real-token-at-all"), 404, "INVITE_NOT_FOUND");
    }

    @Test
    void acceptJoinsAsMemberAndIsIdempotent() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite invite = createInvite(owner, planId, 5);
        TestUser invitee = newUser();

        for (int i = 0; i < 2; i++) {
            postAs(invitee, "/api/v1/invites/" + invite.joinCode() + "/accept", null)
                    .andExpect(status().isOk())
                    .andExpect(jsonPath("$.id").value(planId.toString()))
                    .andExpect(jsonPath("$.myRole").value("MEMBER"));
        }
        assertThat(useCount(invite)).isEqualTo(1);
        getAs(invitee, "/api/v1/plans/" + planId + "/members").andExpect(jsonPath("$", hasSize(2)));
        getAs(invitee, "/api/v1/plans").andExpect(jsonPath("$.items[0].id").value(planId.toString()));
    }

    @Test
    void expiredAndUsedUpInvitesAreGone() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite single = createInvite(owner, planId, 1);
        CreatedInvite expired = createInvite(owner, planId, null);
        expire(expired);

        postAs(newUser(), "/api/v1/invites/" + single.token() + "/accept", null).andExpect(status().isOk());
        expectError(postAs(newUser(), "/api/v1/invites/" + single.token() + "/accept", null), 410, "INVITE_EXPIRED");
        expectError(postAs(newUser(), "/api/v1/invites/" + expired.token() + "/accept", null), 410, "INVITE_EXPIRED");
        expectError(getAs(newUser(), "/api/v1/invites/" + expired.joinCode()), 410, "INVITE_EXPIRED");
    }

    @Test
    void memberWhoLeftCanRejoinWithAnyValidInvite() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite oldInvite = createInvite(owner, planId, null);
        postAs(member, "/api/v1/invites/" + oldInvite.token() + "/accept", null).andExpect(status().isOk());
        postAs(member, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        postAs(member, "/api/v1/invites/" + oldInvite.token() + "/accept", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.myRole").value("MEMBER"));
        getAs(owner, "/api/v1/plans/" + planId + "/members")
                .andExpect(jsonPath("$[?(@.user.id == '%s')].status", member.id()).value("ACTIVE"));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM plan_members WHERE plan_id = ? AND user_id = ?",
                Long.class, planId, member.id())).isEqualTo(1);
    }

    @Test
    void removedMemberNeedsAnInviteCreatedAfterTheRemoval() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite oldInvite = createInvite(owner, planId, null);
        postAs(member, "/api/v1/invites/" + oldInvite.token() + "/accept", null).andExpect(status().isOk());
        deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + member.id()).andExpect(status().isNoContent());

        expectError(postAs(member, "/api/v1/invites/" + oldInvite.token() + "/accept", null), 403,
                "INVITE_NOT_VALID_FOR_USER");
        expectError(getAs(member, "/api/v1/invites/" + oldInvite.token()), 403, "INVITE_NOT_VALID_FOR_USER");

        CreatedInvite newInvite = createInvite(owner, planId, null);
        postAs(member, "/api/v1/invites/" + newInvite.token() + "/accept", null).andExpect(status().isOk());
    }

    @Test
    void invitesOfADeletedPlanAreNotFound() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite invite = createInvite(owner, planId, null);
        postAs(owner, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        expectError(getAs(newUser(), "/api/v1/invites/" + invite.token()), 404, "INVITE_NOT_FOUND");
        expectError(postAs(newUser(), "/api/v1/invites/" + invite.token() + "/accept", null), 404,
                "INVITE_NOT_FOUND");
    }

    @Test
    void concurrentAcceptsNeverExceedMaxUses() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite invite = createInvite(owner, planId, 2);
        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 6; i++) {
            TestUser invitee = newUser();
            calls.add(() -> postAs(invitee, "/api/v1/invites/" + invite.token() + "/accept", null)
                    .andReturn().getResponse().getStatus());
        }

        List<Integer> statuses = inParallel(calls);

        assertThat(statuses).filteredOn(s -> s == 200).hasSize(2);
        assertThat(statuses).filteredOn(s -> s == 410).hasSize(4);
        assertThat(useCount(invite)).isEqualTo(2);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM plan_members WHERE plan_id = ? AND status = 'ACTIVE'",
                Long.class, planId)).isEqualTo(3);
    }

    @Test
    void sameUserAcceptingTwiceAtOnceTakesOneUse() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        CreatedInvite invite = createInvite(owner, planId, 5);
        TestUser invitee = newUser();
        Callable<Integer> accept = () -> postAs(invitee, "/api/v1/invites/" + invite.token() + "/accept", null)
                .andReturn().getResponse().getStatus();

        assertThat(inParallel(List.of(accept, accept, accept))).containsOnly(200);
        assertThat(useCount(invite)).isEqualTo(1);
    }

    private void expire(CreatedInvite invite) {
        jdbc.update("UPDATE plan_invites SET expires_at = now() - interval '1 minute' WHERE id = ?", invite.id());
    }

    private int useCount(CreatedInvite invite) {
        return jdbc.queryForObject("SELECT use_count FROM plan_invites WHERE id = ?", Integer.class, invite.id());
    }
}
