package com.planplaytogether.chat.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.expense.api.ExpenseApiTestSupport;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.ResultActions;

class ChatControllerIT extends ExpenseApiTestSupport {

    @Test
    void membersPostAndPageThroughMessages() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        UUID clientMsgId = UUID.randomUUID();
        String family = "Dinner at 8? 👨‍👩‍👧\nBring cash";

        String first = post(a, planId, text(clientMsgId, family))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.clientMsgId").value(clientMsgId.toString()))
                .andExpect(jsonPath("$.type").value("TEXT"))
                .andExpect(jsonPath("$.sender.id").value(a.id().toString()))
                .andExpect(jsonPath("$.body").value(family))
                .andExpect(jsonPath("$.imageUrl").doesNotExist())
                .andExpect(jsonPath("$.ref").doesNotExist())
                .andReturn().getResponse().getContentAsString();
        String firstId = JsonPath.read(first, "$.id");

        // A resend (lost answer) returns the original, whatever the body says now.
        post(a, planId, text(clientMsgId, "edited"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(firstId))
                .andExpect(jsonPath("$.body").value(family));
        UUID otherPlan = createPlan(a);
        expectFieldError(post(a, otherPlan, text(clientMsgId, "hi")), "clientMsgId");

        String second = idOf(post(b, planId, text(UUID.randomUUID(), "On my way")));
        String third = idOf(post(a, planId, text(UUID.randomUUID(), "Great")));
        String page = getAs(b, "/api/v1/plans/" + planId + "/messages?limit=2")
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        List<String> ids = JsonPath.read(page, "$.items[*].id");
        assertThat(ids).startsWith(third);
        String rest = getAs(b, "/api/v1/plans/" + planId + "/messages?limit=100&cursor="
                + JsonPath.read(page, "$.nextCursor")).andReturn().getResponse().getContentAsString();
        List<String> all = new java.util.ArrayList<>(ids);
        all.addAll(JsonPath.read(rest, "$.items[*].id"));
        assertThat(all).contains(firstId, second, third).doesNotHaveDuplicates();
        assertThat(rest).doesNotContain("nextCursor");
        expectFieldError(getAs(a, "/api/v1/plans/" + planId + "/messages?limit=101"), "limit");
    }

    @Test
    void concurrentResendsCreateOneMessage() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        UUID textId = UUID.randomUUID();
        UUID imageClientId = UUID.randomUUID();
        UUID image = upload(a, "CHAT_IMAGE");
        String imageJson = "{\"clientMsgId\":\"%s\",\"type\":\"IMAGE\",\"mediaId\":\"%s\"}"
                .formatted(imageClientId, image);

        List<java.util.concurrent.Callable<Integer>> calls = new java.util.ArrayList<>();
        for (int i = 0; i < 3; i++) {
            calls.add(() -> post(a, planId, text(textId, "same")).andReturn().getResponse().getStatus());
            calls.add(() -> post(a, planId, imageJson).andReturn().getResponse().getStatus());
        }
        List<Integer> statuses = inParallel(calls);

        assertThat(statuses).containsOnly(200, 201).filteredOn(s -> s == 201).hasSize(2);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM chat_messages WHERE plan_id = ? AND type <> 'SYSTEM'",
                Long.class, planId)).isEqualTo(2);
    }

    @Test
    void messagesAreValidated() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        expectFieldError(post(a, planId, "{\"type\":\"TEXT\",\"body\":\"hi\"}"), "clientMsgId");
        expectFieldError(post(a, planId, """
                {"clientMsgId":"%s","type":"SYSTEM","body":"hi"}""".formatted(UUID.randomUUID())), "type");
        expectFieldError(post(a, planId, text(UUID.randomUUID(), "   ")), "body");
        expectFieldError(post(a, planId, text(UUID.randomUUID(), "x".repeat(4001))), "body");
        expectFieldError(post(a, planId, text(UUID.randomUUID(), "a‮b")), "body");
        expectFieldError(post(a, planId, """
                {"clientMsgId":"%s","type":"TEXT","body":"hi","mediaId":"%s"}"""
                .formatted(UUID.randomUUID(), upload(a, "CHAT_IMAGE"))), "mediaId");
        expectFieldError(post(a, planId, """
                {"clientMsgId":"%s","type":"IMAGE"}""".formatted(UUID.randomUUID())), "mediaId");
        post(a, planId, text(UUID.randomUUID(), "x".repeat(4000))).andExpect(status().isCreated());
    }

    @Test
    void imageMessagesUseTheSendersChatImageUpload() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);

        post(a, planId, image(upload(a, "CHAT_IMAGE"), "Sunset"))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.type").value("IMAGE"))
                .andExpect(jsonPath("$.imageUrl").isNotEmpty())
                .andExpect(jsonPath("$.body").value("Sunset"));
        post(a, planId, image(upload(a, "CHAT_IMAGE"), null)).andExpect(status().isCreated());
        expectError(post(b, planId, image(upload(a, "CHAT_IMAGE"), null)), 404, "MEDIA_NOT_FOUND");
        expectError(post(a, planId, image(upload(a, "RECEIPT"), null)), 404, "MEDIA_NOT_FOUND");
        expectError(post(a, planId, image(uploadOnly(a, "CHAT_IMAGE", PNG), null)), 422, "MEDIA_NOT_READY");
    }

    @Test
    void nonMembersCannotReadOrWrite() throws Exception {
        TestUser a = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);
        String id = idOf(post(a, planId, text(UUID.randomUUID(), "hi")));

        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/messages"), 403, "NOT_PLAN_MEMBER");
        expectError(post(outsider, planId, text(UUID.randomUUID(), "hi")), 403, "NOT_PLAN_MEMBER");
        expectError(postAs(outsider, "/api/v1/plans/" + planId + "/messages/read",
                "{\"lastReadMessageId\":\"" + id + "\"}"), 403, "NOT_PLAN_MEMBER");
    }

    @Test
    void unreadCountsFollowTheReadMarker() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        String early = idOf(post(a, planId, text(UUID.randomUUID(), "before b joined")));
        join(a, planId, b);
        awaitMessages(a, planId, 2);   // + "… joined the plan"

        // b: nothing from before joining, not their own join message.
        expectUnread(b, planId, 0);
        String fromA = idOf(post(a, planId, text(UUID.randomUUID(), "welcome")));
        post(b, planId, text(UUID.randomUUID(), "thanks")).andExpect(status().isCreated());
        expectUnread(b, planId, 1);
        expectUnread(a, planId, 2);   // the join message and b's reply

        markRead(b, planId, fromA).andExpect(status().isNoContent());
        expectUnread(b, planId, 0);
        markRead(b, planId, early).andExpect(status().isNoContent());   // never moves backwards
        expectUnread(b, planId, 0);
        expectError(markRead(b, planId, UUID.randomUUID().toString()), 404, "MESSAGE_NOT_FOUND");
        expectError(markRead(b, createPlan(b), fromA), 404, "MESSAGE_NOT_FOUND");
    }

    @Test
    void domainEventsBecomeSystemMessages() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        UUID expense = equalExpense(planId, a, 1855, a, b);

        String page = awaitMessages(a, planId, 2);
        List<String> bodies = JsonPath.read(page, "$.items[?(@.type == 'SYSTEM')].body");
        assertThat(bodies).anySatisfy(body -> assertThat(body).contains("added “Dinner” · EUR 18.55"));
        assertThat(bodies).anySatisfy(body -> assertThat(body).endsWith("joined the plan"));
        getAs(a, "/api/v1/plans/" + planId + "/messages")
                .andExpect(jsonPath("$.items[?(@.ref.type == 'EXPENSE')].ref.id").value(contains(expense.toString())))
                .andExpect(jsonPath("$.items[?(@.type == 'SYSTEM')].sender").value(hasSize(0)));

        deleteAs(a, "/api/v1/expenses/" + expense).andExpect(status().isNoContent());
        String event = postAs(b, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String eventUrl = "/api/v1/events/" + JsonPath.read(event, "$.id");
        patchAs(b, eventUrl, "{\"title\":\"Boat trip\",\"version\":0}")
                .andExpect(status().isOk());   // edits are signalled only, never a SYSTEM message
        equalExpense(planId, b, 600, b);       // not linked
        createExpense(b, planId, withEvent(equalJson("Fuel", b, 400, b),
                UUID.fromString(JsonPath.read(event, "$.id"))))
                .andExpect(status().isCreated());
        deleteAs(b, eventUrl + "?deleteExpenses=true").andExpect(status().isOk());
        postAs(b, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        await().atMost(Duration.ofSeconds(10)).untilAsserted(() -> {
            String all = getAs(a, "/api/v1/plans/" + planId + "/messages?limit=100")
                    .andReturn().getResponse().getContentAsString();   // async listeners: any order
            List<Map<String, Object>> system = JsonPath.read(all, "$.items[?(@.type == 'SYSTEM')]");
            assertThat(system).extracting(message -> (String) message.get("body"))
                    .anySatisfy(body -> assertThat(body).endsWith("deleted “Dinner” · EUR 18.55"))
                    .anySatisfy(body -> assertThat(body).endsWith("added “Boat” to the itinerary"))
                    .anySatisfy(body -> assertThat(body).endsWith("removed “Boat trip” from the itinerary with its expense"))
                    .anySatisfy(body -> assertThat(body).endsWith("left the plan"))
                    .noneSatisfy(body -> assertThat(body).contains("deleted “Fuel”"));   // reported with its event
            // b joined, Dinner added + deleted, Boat added, b's Dinner and Fuel added, Boat removed, b left
            assertThat(system).hasSize(8);
            assertThat(JsonPath.<List<String>>read(all, "$.items[?(@.body =~ /.*deleted.*/)].ref.id"))
                    .containsExactly(expense.toString());
            assertThat(JsonPath.<List<String>>read(all, "$.items[?(@.body =~ /.*itinerary.*/)].ref.type"))
                    .containsExactly("EVENT", "EVENT");
            assertThat(JsonPath.<List<String>>read(all, "$.items[?(@.body =~ /.*left the plan/)].ref.id"))
                    .containsExactly(b.id().toString());
        });
    }

    @Test
    void sendersAreRateLimited() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        for (int i = 0; i < 60; i++) {
            post(a, planId, text(UUID.randomUUID(), "#" + i)).andExpect(status().isCreated());
        }
        expectError(post(a, planId, text(UUID.randomUUID(), "one too many")), 429, "RATE_LIMITED");
    }

    private String awaitMessages(TestUser user, UUID planId, int atLeast) {
        String[] page = new String[1];
        await().atMost(Duration.ofSeconds(10)).untilAsserted(() -> {
            page[0] = getAs(user, "/api/v1/plans/" + planId + "/messages?limit=100")
                    .andReturn().getResponse().getContentAsString();
            assertThat((List<?>) JsonPath.read(page[0], "$.items")).hasSizeGreaterThanOrEqualTo(atLeast);
        });
        return page[0];
    }

    private void expectUnread(TestUser user, UUID planId, int count) throws Exception {
        getAs(user, "/api/v1/plans")
                .andExpect(jsonPath("$.items[?(@.id == '" + planId + "')].unreadCount").value(contains(count)));
    }

    private ResultActions markRead(TestUser user, UUID planId, String messageId) throws Exception {
        return postAs(user, "/api/v1/plans/" + planId + "/messages/read",
                "{\"lastReadMessageId\":\"" + messageId + "\"}");
    }

    private ResultActions post(TestUser user, UUID planId, String json) throws Exception {
        return postAs(user, "/api/v1/plans/" + planId + "/messages", json);
    }

    private static String idOf(ResultActions result) throws Exception {
        return JsonPath.read(result.andExpect(status().isCreated()).andReturn().getResponse().getContentAsString(),
                "$.id");
    }

    private static String text(UUID clientMsgId, String body) {
        return "{\"clientMsgId\":\"%s\",\"type\":\"TEXT\",\"body\":%s}".formatted(clientMsgId, quote(body));
    }

    private static String image(UUID mediaId, String caption) {
        return "{\"clientMsgId\":\"%s\",\"type\":\"IMAGE\",\"mediaId\":\"%s\"%s}".formatted(UUID.randomUUID(),
                mediaId, caption == null ? "" : ",\"body\":" + quote(caption));
    }

    private static String quote(String text) {
        StringBuilder out = new StringBuilder("\"");
        text.chars().forEach(c -> {
            switch (c) {
                case '"' -> out.append("\\\"");
                case '\\' -> out.append("\\\\");
                case '\n' -> out.append("\\n");
                default -> out.append((char) c);
            }
        });
        return out.append('"').toString();
    }
}
