package com.planplaytogether.plan.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.hamcrest.Matchers.hasItem;
import static org.hamcrest.Matchers.hasSize;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.expense.api.ExpenseApiTestSupport;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;

/** Guests (contract §6 "Guests"): people in a plan without an account yet. */
class GuestControllerIT extends ExpenseApiTestSupport {

    @Test
    void anyMemberAddsAGuestWhoCountsAsAMember() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);

        postAs(member, guests(planId), "{\"displayName\":\"  Anna  \"}")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.user.displayName").value("Anna"))
                .andExpect(jsonPath("$.user.isGuest").value(true))
                .andExpect(jsonPath("$.user.handle").doesNotExist())
                .andExpect(jsonPath("$.role").value("MEMBER"))
                .andExpect(jsonPath("$.status").value("ACTIVE"))
                .andExpect(jsonPath("$.addedBy").value(member.id().toString()));

        getAs(owner, "/api/v1/plans/" + planId + "/members")
                .andExpect(jsonPath("$", hasSize(3)))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].user.isGuest", owner.id()).value(hasSize(0)))
                .andExpect(jsonPath("$[?(@.user.id == '%s')].addedBy", owner.id()).value(hasSize(0)));
        getAs(owner, "/api/v1/plans/" + planId).andExpect(jsonPath("$.memberCount").value(3));

        Map<String, Object> row = jdbc.queryForMap(
                "SELECT kind, email, phone_e164 FROM users WHERE display_name = 'Anna' AND kind = 'GUEST' "
                        + "AND id IN (SELECT user_id FROM plan_members WHERE plan_id = ?)", planId);
        assertThat(row.get("email")).isNull();
        assertThat(row.get("phone_e164")).isNull();
    }

    @Test
    void addingAGuestIsToldInTheChat() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        postAs(owner, guests(planId), "{\"displayName\":\"Anna\"}").andExpect(status().isCreated());

        await().atMost(Duration.ofSeconds(10)).untilAsserted(() -> {
            String page = getAs(owner, "/api/v1/plans/" + planId + "/messages?limit=100")
                    .andReturn().getResponse().getContentAsString();
            List<String> bodies = JsonPath.read(page, "$.items[?(@.type == 'SYSTEM')].body");
            assertThat(bodies).anySatisfy(body -> assertThat(body).endsWith("added Anna as a guest"));
        });
    }

    @Test
    void guestsTakePartInExpensesButCantSettle() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        TestUser guest = addGuest(owner, planId, "Anna");

        equalExpense(planId, owner, 900, owner, guest);

        getAs(owner, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.members[?(@.user.id == '%s')].net.amountMinor", guest.id()).value(450))
                .andExpect(jsonPath("$.me.members[?(@.user.id == '%s')].user.isGuest", guest.id()).value(true));
        getAs(owner, "/api/v1/plans/" + planId + "/spending").andExpect(status().isOk());

        // A guest paid, the owner owes them: settling up waits until the guest has an account.
        createExpense(owner, planId, equalJson("Taxi", guest, 2_000, owner, guest)).andExpect(status().isCreated());
        var settle = post("/api/v1/plans/" + planId + "/settlements")
                .header("Authorization", "Bearer " + owner.token())
                .header("Idempotency-Key", UUID.randomUUID().toString())
                .contentType(MediaType.APPLICATION_JSON)
                .content("""
                        {"toUserId":"%s","amount":{"amountMinor":100,"currency":"EUR"},"proofMediaId":"%s"}"""
                        .formatted(guest.id(), upload(owner, "PROOF")));
        expectError(mvc.perform(settle), 422, "GUEST_CANNOT_SETTLE");
    }

    @Test
    void owingAGuestKeepsAMemberInThePlan() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        TestUser guest = addGuest(owner, planId, "Anna");
        createExpense(member, planId, equalJson("Taxi", guest, 1_000, member, guest)).andExpect(status().isCreated());

        postAs(member, "/api/v1/plans/" + planId + "/leave", null)
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("MEMBER_HAS_OPEN_BALANCE"))
                .andExpect(jsonPath("$.details.balances[0].with.isGuest").value(true));
    }

    @Test
    void aGuestsProfileSaysItIsAGuest() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        TestUser guest = addGuest(owner, planId, "Anna");

        getAs(owner, "/api/v1/users/" + guest.id())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isGuest").value(true))
                .andExpect(jsonPath("$.displayName").value("Anna"));
    }

    @Test
    void onlyWhoeverAddedTheGuestOrTheOwnerRenamesOrRemovesIt() throws Exception {
        TestUser owner = newUser();
        TestUser adder = newUser();
        TestUser other = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, adder);
        join(owner, planId, other);
        TestUser guest = addGuest(adder, planId, "Anna");
        String url = guests(planId) + "/" + guest.id();

        expectError(patchAs(other, url, "{\"displayName\":\"Annie\"}"), 403, "FORBIDDEN");
        expectError(deleteAs(other, url), 403, "FORBIDDEN");
        patchAs(adder, url, "{\"displayName\":\"Annie\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.displayName").value("Annie"));
        patchAs(owner, url, "{\"displayName\":\"Anna B.\"}")
                .andExpect(jsonPath("$.user.displayName").value("Anna B."));
        expectFieldError(patchAs(owner, url, "{\"displayName\":\"   \"}"), "displayName");
        expectFieldError(patchAs(owner, url, "{\"displayName\":\"" + "x".repeat(61) + "\"}"), "displayName");
        expectFieldError(postAs(owner, guests(planId), "{}"), "displayName");

        deleteAs(owner, url).andExpect(status().isNoContent());
        expectError(deleteAs(owner, url), 404, "USER_NOT_FOUND");
    }

    @Test
    void aGuestInAnExpenseCannotBeRemoved() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        TestUser payer = addGuest(owner, planId, "Pays");
        TestUser sharer = addGuest(owner, planId, "Shares");
        UUID paid = equalExpense(planId, owner, 600, owner, sharer);
        createExpense(owner, planId, equalJson("Taxi", payer, 300, owner)).andExpect(status().isCreated());

        deleteAs(owner, guests(planId) + "/" + sharer.id())
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("GUEST_IN_USE"))
                .andExpect(jsonPath("$.details.expenseCount").value(1));
        expectError(deleteAs(owner, guests(planId) + "/" + payer.id()), 409, "GUEST_IN_USE");

        deleteAs(owner, "/api/v1/expenses/" + paid).andExpect(status().isNoContent());
        deleteAs(owner, guests(planId) + "/" + sharer.id()).andExpect(status().isNoContent());
    }

    @Test
    void aRemovedGuestIsGoneFromEventsAndTheMemberLists() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        TestUser guest = addGuest(owner, planId, "Anna");
        String created = postAs(owner, "/api/v1/plans/" + planId + "/events",
                "{\"title\":\"Dinner\",\"attendeeIds\":[\"" + owner.id() + "\",\"" + guest.id() + "\"]}")
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String eventId = JsonPath.read(created, "$.id");
        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.attendees[*].id").value(containsInAnyOrder(owner.id().toString(), guest.id().toString())));

        deleteAs(owner, guests(planId) + "/" + guest.id()).andExpect(status().isNoContent());

        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.attendeeCount").value(1))
                .andExpect(jsonPath("$.attendees[*].id").value(not(hasItem(guest.id().toString()))));
        getAs(owner, "/api/v1/plans/" + planId + "/members?includeFormer=true").andExpect(jsonPath("$", hasSize(1)));
        getAs(owner, "/api/v1/plans/" + planId).andExpect(jsonPath("$.memberCount").value(1));
    }

    @Test
    void guestsCantOwnOrKeepThePlan() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        TestUser guest = addGuest(owner, planId, "Anna");

        expectFieldError(postAs(owner, "/api/v1/plans/" + planId + "/transfer-ownership",
                "{\"newOwnerId\":\"" + guest.id() + "\"}"), "newOwnerId");
        expectFieldError(deleteAs(owner, "/api/v1/plans/" + planId + "/members/" + guest.id()), "userId");

        // Only a guest left: the owner leaves like the last member, and the plan is deleted (restorable).
        postAs(owner, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        getAs(owner, "/api/v1/plans/deleted").andExpect(status().isOk());
        assertThat(jdbc.queryForObject("SELECT deleted_at IS NOT NULL FROM plans WHERE id = ?", Boolean.class, planId))
                .isTrue();
    }

    @Test
    void onlyMembersTouchGuests() throws Exception {
        TestUser owner = newUser();
        TestUser outsider = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);
        TestUser guest = addGuest(owner, planId, "Anna");

        expectError(postAs(outsider, guests(planId), "{\"displayName\":\"Ben\"}"), 403, "NOT_PLAN_MEMBER");
        expectError(patchAs(outsider, guests(planId) + "/" + guest.id(), "{\"displayName\":\"Ben\"}"), 403,
                "NOT_PLAN_MEMBER");
        expectError(deleteAs(outsider, guests(planId) + "/" + guest.id()), 403, "NOT_PLAN_MEMBER");
        expectError(postAs(owner, guests(UUID.randomUUID()), "{\"displayName\":\"Ben\"}"), 404, "PLAN_NOT_FOUND");
        // A real member is not a guest.
        expectError(patchAs(owner, guests(planId) + "/" + member.id(), "{\"displayName\":\"Ben\"}"), 404,
                "USER_NOT_FOUND");
        // A guest of another plan is not this plan's.
        UUID otherPlan = createPlan(owner);
        expectError(deleteAs(owner, guests(otherPlan) + "/" + guest.id()), 404, "USER_NOT_FOUND");
        expectError(patchAs(owner, guests(otherPlan) + "/" + guest.id(), "{\"displayName\":\"Ben\"}"), 404,
                "USER_NOT_FOUND");
    }

    private static String guests(UUID planId) {
        return "/api/v1/plans/" + planId + "/guests";
    }

    /** A guest as a {@link TestUser} without a token, for the expense helpers. */
    private TestUser addGuest(TestUser by, UUID planId, String name) throws Exception {
        String body = postAs(by, guests(planId), "{\"displayName\":\"" + name + "\"}")
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return withoutToken(UUID.fromString(JsonPath.read(body, "$.user.id")));
    }
}
