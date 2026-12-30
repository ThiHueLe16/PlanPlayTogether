package com.planplaytogether.chat.api;

import static org.awaitility.Awaitility.await;
import static org.hamcrest.Matchers.contains;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.chat.service.PlanActivityCleanupJob;
import com.planplaytogether.expense.api.ExpenseApiTestSupport;
import java.time.Duration;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.web.servlet.ResultActions;

/** Per-section unread counts (contract §6) and {@code PUT /plans/{id}/seen/{section}}. */
class PlanUnreadIT extends ExpenseApiTestSupport {

    @Autowired
    private PlanActivityCleanupJob cleanup;

    @Test
    void othersJoiningIsChatNewsButNotMyOwnJoin() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);

        awaitUnread(a, planId, 1, 0, 0);   // "b joined the plan"
        expectUnread(b, planId, 0, 0, 0);
    }

    @Test
    void anEventDeletedWithItsExpensesIsNewsInBothSections() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        String event = postAs(b, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        UUID eventId = UUID.fromString(JsonPath.read(event, "$.id"));
        createExpense(b, planId, withEvent(equalJson("Fuel", b, 400, a, b), eventId)).andExpect(status().isCreated());
        awaitUnread(a, planId, 1, 1, 1);
        seen(a, planId, "itinerary").andExpect(status().isNoContent());
        seen(a, planId, "expenses").andExpect(status().isNoContent());
        expectUnread(a, planId, 1, 0, 0);

        deleteAs(b, "/api/v1/events/" + eventId + "?deleteExpenses=true").andExpect(status().isOk());

        awaitUnread(a, planId, 1, 1, 1);
    }

    @Test
    void oldChangesAreCleanedUp() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        postAs(b, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Old\"}").andExpect(status().isCreated());
        awaitUnread(a, planId, 1, 1, 0);
        jdbc.update("UPDATE plan_activity SET created_at = now() - interval '91 days' WHERE plan_id = ?", planId);

        cleanup.run();

        expectUnread(a, planId, 1, 0, 0);
    }

    @Test
    void othersChangesShowInTheirSectionUntilSeen() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);

        String event = postAs(b, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String eventUrl = "/api/v1/events/" + JsonPath.read(event, "$.id");
        patchAs(b, eventUrl, "{\"title\":\"Boat trip\",\"version\":0}").andExpect(status().isOk());
        equalExpense(planId, b, 600, a, b);
        postAs(b, "/api/v1/plans/" + planId + "/messages",
                "{\"clientMsgId\":\"" + UUID.randomUUID() + "\",\"type\":\"TEXT\",\"body\":\"hi\"}")
                .andExpect(status().isCreated());

        // One event (created + edited = one thing with news), one expense; chat: "b joined" and "hi".
        awaitUnread(a, planId, 2, 1, 1);
        expectUnread(b, planId, 0, 0, 0);   // nothing of one's own is news
        getAs(a, "/api/v1/plans/" + planId)   // the plan screen shows the same
                .andExpect(jsonPath("$.unread.itinerary").value(1))
                .andExpect(jsonPath("$.unread.expenses").value(1))
                .andExpect(jsonPath("$.unread.chat").value(2))
                .andExpect(jsonPath("$.unreadCount").value(4));

        seen(a, planId, "itinerary").andExpect(status().isNoContent());
        expectUnread(a, planId, 2, 0, 1);
        seen(a, planId, "itinerary").andExpect(status().isNoContent());   // idempotent
        expectUnread(a, planId, 2, 0, 1);

        patchAs(b, eventUrl, "{\"title\":\"Boat tour\",\"version\":1}").andExpect(status().isOk());
        awaitUnread(a, planId, 2, 1, 1);   // a new change after seen counts again

        seen(a, planId, "expenses").andExpect(status().isNoContent());
        expectUnread(a, planId, 2, 1, 0);
    }

    @Test
    void nothingFromBeforeJoiningIsNews() throws Exception {
        TestUser a = newUser();
        TestUser c = newUser();
        UUID planId = createPlan(a);
        postAs(a, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Museum\"}").andExpect(status().isCreated());
        equalExpense(planId, a, 900, a);
        await().atMost(Duration.ofSeconds(10)).until(() -> jdbc.queryForObject(   // the async listener recorded both
                "SELECT count(*) FROM plan_activity WHERE plan_id = ?", Long.class, planId) == 2);
        join(a, planId, c);

        expectUnread(c, planId, 0, 0, 0);
        getAs(c, "/api/v1/plans/" + planId).andExpect(jsonPath("$.unreadCount").value(0));
    }

    @Test
    void anUnknownSectionOrAnOutsiderIsRefused() throws Exception {
        TestUser a = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);

        expectFieldError(seen(a, planId, "photos"), "section");
        expectFieldError(seen(a, planId, "ITINERARY"), "section");   // lower case in the URL
        expectError(seen(outsider, planId, "itinerary"), 403, "NOT_PLAN_MEMBER");
        expectError(seen(outsider, UUID.randomUUID(), "expenses"), 404, "PLAN_NOT_FOUND");
    }

    private ResultActions seen(TestUser user, UUID planId, String section) throws Exception {
        return putAs(user, "/api/v1/plans/" + planId + "/seen/" + section, "");
    }

    private void awaitUnread(TestUser user, UUID planId, int chat, int itinerary, int expenses) {
        await().atMost(Duration.ofSeconds(10)).untilAsserted(() -> expectUnread(user, planId, chat, itinerary, expenses));
    }

    private void expectUnread(TestUser user, UUID planId, int chat, int itinerary, int expenses) throws Exception {
        String plan = "$.items[?(@.id == '" + planId + "')]";
        getAs(user, "/api/v1/plans")
                .andExpect(jsonPath(plan + ".unread.chat").value(contains(chat)))
                .andExpect(jsonPath(plan + ".unread.itinerary").value(contains(itinerary)))
                .andExpect(jsonPath(plan + ".unread.expenses").value(contains(expenses)))
                .andExpect(jsonPath(plan + ".unreadCount").value(contains(chat + itinerary + expenses)));
    }
}
