package com.planplaytogether.expense.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import org.junit.jupiter.api.Test;

class ExpenseControllerIT extends ExpenseApiTestSupport {

    @Test
    void createSplitsEquallyWithRemainderByUserId() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        join(owner, planId, c);
        TestUser[] ordered = canonical(owner, b, c);

        createExpense(b, planId, equalJson("  Ramen ", owner, 1000, owner, b, c))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.title").value("Ramen"))
                .andExpect(jsonPath("$.paidBy.id").value(owner.id().toString()))
                .andExpect(jsonPath("$.amount.amountMinor").value(1000))
                .andExpect(jsonPath("$.amount.currency").value("EUR"))
                .andExpect(jsonPath("$.original.amountMinor").value(1000))
                .andExpect(jsonPath("$.fx.rate").value("1.00000000"))
                .andExpect(jsonPath("$.fx.source").value("NONE"))
                .andExpect(jsonPath("$.fx.asOf").doesNotExist())
                .andExpect(jsonPath("$.eventId").doesNotExist())
                .andExpect(jsonPath("$.participantCount").value(3))
                .andExpect(jsonPath("$.myShare.amountMinor").isNumber())
                .andExpect(jsonPath("$.splitType").value("EQUAL"))
                .andExpect(jsonPath("$.splits[*].user.id").value(contains(
                        ordered[0].id().toString(), ordered[1].id().toString(), ordered[2].id().toString())))
                .andExpect(jsonPath("$.splits[*].share.amountMinor").value(contains(334, 333, 333)))
                .andExpect(jsonPath("$.splits[0].sharesWeight").doesNotExist())
                .andExpect(jsonPath("$.createdBy.id").value(b.id().toString()))
                .andExpect(jsonPath("$.receiptUrl").doesNotExist())
                .andExpect(jsonPath("$.version").value(0));
    }

    @Test
    void createConvertsForeignCurrencyOnce() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);

        String body = createExpense(owner, planId, """
                {"title":"Sushi","paidBy":"%s","original":{"amountMinor":3000,"currency":"JPY"},
                 "fx":{"rate":"0.0062","source":"SUGGESTED","asOf":"2026-12-13T09:00:00.123456789Z"},
                 "splitType":"SHARES","participants":[{"userId":"%s","shares":2},{"userId":"%s","shares":1}]}
                """.formatted(owner.id(), owner.id(), b.id()))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.amount.amountMinor").value(1860))
                .andExpect(jsonPath("$.amount.currency").value("EUR"))
                .andExpect(jsonPath("$.original.amountMinor").value(3000))
                .andExpect(jsonPath("$.original.currency").value("JPY"))
                .andExpect(jsonPath("$.fx.rate").value("0.00620000"))
                .andExpect(jsonPath("$.fx.source").value("SUGGESTED"))
                .andExpect(jsonPath("$.fx.asOf").value("2026-12-13T09:00:00.123456Z"))
                .andExpect(jsonPath("$.splits[?(@.user.id == '%s')].share.amountMinor", owner.id()).value(1240))
                .andExpect(jsonPath("$.splits[?(@.user.id == '%s')].sharesWeight", owner.id()).value(2))
                .andExpect(jsonPath("$.splits[?(@.user.id == '%s')].share.amountMinor", b.id()).value(620))
                .andReturn().getResponse().getContentAsString();

        // A reload returns exactly what the create answered.
        String id = JsonPath.read(body, "$.id");
        String reloaded = getAs(owner, "/api/v1/expenses/" + id).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        assertThat(reloaded).isEqualTo(body);
    }

    @Test
    void createRejectsFxProblems() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String template = """
                {"title":"Taxi","paidBy":"%s","original":{"amountMinor":%d,"currency":"%s"},%s
                 "splitType":"EQUAL","participants":[{"userId":"%s"}]}""";

        expectError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "JPY", "", owner.id())),
                422, "FX_RATE_REQUIRED");
        expectError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "EUR",
                "\"fx\":{\"rate\":\"1\",\"source\":\"MANUAL\"},", owner.id())), 422, "CURRENCY_MISMATCH");
        expectError(createExpense(owner, planId, template.formatted(owner.id(), 1, "JPY",
                "\"fx\":{\"rate\":\"0.001\",\"source\":\"MANUAL\"},", owner.id())), 422, "AMOUNT_TOO_SMALL");
        expectFieldError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "JPY",
                "\"fx\":{\"rate\":\"0.000000001\",\"source\":\"MANUAL\"},", owner.id())), "fx.rate");
        expectFieldError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "JPY",
                "\"fx\":{\"rate\":\"1e-3\",\"source\":\"MANUAL\"},", owner.id())), "fx.rate");
        expectFieldError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "JPY",
                "\"fx\":{\"rate\":\"0.0062\",\"source\":\"SUGGESTED\"},", owner.id())), "fx.asOf");
        expectFieldError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "JPY",
                "\"fx\":{\"rate\":\"1\",\"source\":\"NONE\"},", owner.id())), "fx.source");
        expectFieldError(createExpense(owner, planId, template.formatted(owner.id(), 3000, "XXX", "", owner.id())),
                "original.currency");
        expectFieldError(createExpense(owner, planId, template.formatted(owner.id(), 0, "EUR", "", owner.id())),
                "original.amountMinor");
        expectFieldError(createExpense(owner, planId,
                template.formatted(owner.id(), 1_000_000_000_001L, "EUR", "", owner.id())), "original.amountMinor");
    }

    @Test
    void createRejectsSplitAndMembershipProblems() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);

        expectError(createExpense(owner, planId, """
                {"title":"Taxi","paidBy":"%s","original":{"amountMinor":1000,"currency":"EUR"},"splitType":"EXACT",
                 "participants":[{"userId":"%s","amountMinor":600},{"userId":"%s","amountMinor":300}]}
                """.formatted(owner.id(), owner.id(), b.id())), 422, "SPLIT_SUM_MISMATCH");
        expectError(createExpense(owner, planId, equalJson("Taxi", owner, 1000)), 422, "NO_PARTICIPANTS");
        createExpense(owner, planId, equalJson("Taxi", owner, 1000, owner, outsider))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.code").value("PARTICIPANT_NOT_MEMBER"))
                .andExpect(jsonPath("$.details.userIds").value(contains(outsider.id().toString())));
        expectError(createExpense(owner, planId, equalJson("Taxi", outsider, 1000, owner)), 422,
                "PARTICIPANT_NOT_MEMBER");
        expectError(createExpense(owner, planId, """
                {"title":"Taxi","paidBy":"%s","original":{"amountMinor":1000,"currency":"EUR"},"splitType":"EQUAL",
                 "participants":[{"userId":"%s","shares":2}]}""".formatted(owner.id(), owner.id())),
                400, "VALIDATION_FAILED");
        expectFieldError(createExpense(owner, planId, equalJson(" ", owner, 1000, owner)), "title");
        expectError(createExpense(owner, planId, withReceipt(equalJson("Taxi", owner, 1000, owner),
                UUID.randomUUID())), 404, "MEDIA_NOT_FOUND");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM expenses WHERE plan_id = ?", Long.class, planId))
                .isZero();
    }

    @Test
    void createNeedsAnIdempotencyKey() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);

        expectFieldError(createExpense(owner, planId, equalJson("Taxi", owner, 1000, owner), null),
                "Idempotency-Key");
        expectFieldError(createExpense(owner, planId, equalJson("Taxi", owner, 1000, owner), "x".repeat(101)),
                "Idempotency-Key");
    }

    @Test
    void expensesLinkToEventsOfTheSamePlanOnly() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID otherPlan = createPlan(owner, "Other");
        UUID eventId = createEvent(owner, planId, "Dinner");
        UUID foreignEvent = createEvent(owner, otherPlan, "Lunch");

        expectError(createExpense(owner, planId, withEvent(equalJson("Wine", owner, 1000, owner), foreignEvent)),
                404, "EVENT_NOT_FOUND");
        createExpense(owner, planId, withEvent(equalJson("Wine", owner, 1500, owner), eventId))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.eventId").value(eventId.toString()))
                .andExpect(jsonPath("$.eventTitle").value("Dinner"));
        equalExpense(planId, owner, 700, owner);

        getAs(owner, "/api/v1/plans/" + planId + "/expenses?eventId=" + eventId)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items", hasSize(1)))
                .andExpect(jsonPath("$.items[0].eventTitle").value("Dinner"));
        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.expenseTotal.amountMinor").value(1500))
                .andExpect(jsonPath("$.expenseTotal.currency").value("EUR"));
    }

    @Test
    void listIsPagedNewestFirst() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        UUID first = equalExpense(planId, owner, 100, owner, b);
        UUID second = equalExpense(planId, owner, 200, owner);
        UUID third = equalExpense(planId, b, 300, b);

        String page = getAs(owner, "/api/v1/plans/" + planId + "/expenses?limit=2")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[*].id").value(contains(third.toString(), second.toString())))
                .andExpect(jsonPath("$.items[0].myShare").doesNotExist())
                .andExpect(jsonPath("$.items[1].myShare.amountMinor").value(200))
                .andExpect(jsonPath("$.items[1].participantCount").value(1))
                .andExpect(jsonPath("$.nextCursor").isNotEmpty())
                .andReturn().getResponse().getContentAsString();
        String cursor = JsonPath.read(page, "$.nextCursor");
        getAs(owner, "/api/v1/plans/" + planId + "/expenses?limit=2&cursor=" + cursor)
                .andExpect(jsonPath("$.items[*].id").value(contains(first.toString())))
                .andExpect(jsonPath("$.items[0].myShare.amountMinor").value(50))
                .andExpect(jsonPath("$.nextCursor").doesNotExist());

        expectFieldError(getAs(owner, "/api/v1/plans/" + planId + "/expenses?limit=0"), "limit");
        expectFieldError(getAs(owner, "/api/v1/plans/" + planId + "/expenses?limit=101"), "limit");
        expectFieldError(getAs(owner, "/api/v1/plans/" + planId + "/expenses?cursor=nope"), "cursor");
    }

    @Test
    void nonMembersGet403AndUnknownExpenses404() throws Exception {
        TestUser owner = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(owner);
        UUID expenseId = equalExpense(planId, owner, 1000, owner);

        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/expenses"), 403, "NOT_PLAN_MEMBER");
        expectError(createExpense(outsider, planId, equalJson("X", owner, 1000, owner)), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(outsider, "/api/v1/expenses/" + expenseId), 403, "NOT_PLAN_MEMBER");
        expectError(patchAs(outsider, "/api/v1/expenses/" + expenseId,
                withVersion(equalJson("X", owner, 1000, owner), 0)), 403, "NOT_PLAN_MEMBER");
        expectError(deleteAs(outsider, "/api/v1/expenses/" + expenseId), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(owner, "/api/v1/expenses/" + UUID.randomUUID()), 404, "EXPENSE_NOT_FOUND");
    }

    @Test
    void updateReplacesTheExpenseWithOptimisticLocking() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        join(owner, planId, c);
        UUID expenseId = equalExpense(planId, b, 900, b, c);
        String url = "/api/v1/expenses/" + expenseId;

        // Same values: nothing changes, version stays.
        patchAs(b, url, withVersion(equalJson("Dinner", b, 900, b, c), 0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.version").value(0));
        // c is only a participant: not allowed.
        expectError(patchAs(c, url, withVersion(equalJson("Dinner", b, 900, b, c), 0)), 403, "FORBIDDEN");
        expectError(deleteAs(c, url), 403, "FORBIDDEN");

        patchAs(owner, url, withVersion(equalJson("Late dinner", c, 1200, owner, b, c), 0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("Late dinner"))
                .andExpect(jsonPath("$.paidBy.id").value(c.id().toString()))
                .andExpect(jsonPath("$.amount.amountMinor").value(1200))
                .andExpect(jsonPath("$.participantCount").value(3))
                .andExpect(jsonPath("$.splits[*].share.amountMinor").value(contains(400, 400, 400)))
                .andExpect(jsonPath("$.createdBy.id").value(b.id().toString()))
                .andExpect(jsonPath("$.version").value(1));
        assertThat(jdbc.queryForList("SELECT DISTINCT paid_by FROM expense_splits WHERE expense_id = ?",
                UUID.class, expenseId)).containsExactly(c.id());

        patchAs(b, url, withVersion(equalJson("Dinner", b, 900, b, c), 0))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("VERSION_CONFLICT"))
                .andExpect(jsonPath("$.details.currentVersion").value(1));
        expectFieldError(patchAs(b, url, equalJson("Dinner", b, 900, b, c)), "version");
    }

    @Test
    void deleteIsSoftAndOnlyForCreatorPayerOrOwner() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        UUID expenseId = equalExpense(planId, b, 900, owner, b);

        deleteAs(owner, "/api/v1/expenses/" + expenseId).andExpect(status().isNoContent());
        expectError(getAs(b, "/api/v1/expenses/" + expenseId), 404, "EXPENSE_NOT_FOUND");
        expectError(deleteAs(owner, "/api/v1/expenses/" + expenseId), 404, "EXPENSE_NOT_FOUND");
        getAs(b, "/api/v1/plans/" + planId + "/expenses").andExpect(jsonPath("$.items", hasSize(0)));
        assertThat(jdbc.queryForObject("SELECT deleted_at IS NOT NULL FROM expenses WHERE id = ?", Boolean.class,
                expenseId)).isTrue();
    }

    @Test
    void expensesOfFormerMembersKeepTheirMoneyFields() throws Exception {
        TestUser owner = newUser();
        TestUser leaver = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, leaver);
        // leaver paid only for themselves: no balance, so they may leave.
        UUID expenseId = equalExpense(planId, leaver, 500, leaver);
        postAs(leaver, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        String url = "/api/v1/expenses/" + expenseId;

        getAs(owner, url).andExpect(jsonPath("$.paidBy.isFormerMember").value(true));
        expectError(patchAs(owner, url, withVersion(equalJson("Museum", leaver, 600, leaver), 0)), 409,
                "EXPENSE_HAS_FORMER_MEMBER");
        patchAs(owner, url, withVersion(equalJson("Museum", leaver, 500, leaver), 0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("Museum"))
                .andExpect(jsonPath("$.version").value(1));
        expectError(deleteAs(owner, url), 409, "EXPENSE_HAS_FORMER_MEMBER");
        // Nobody can put a former member into a new expense.
        expectError(createExpense(owner, planId, equalJson("Taxi", owner, 500, owner, leaver)), 422,
                "PARTICIPANT_NOT_MEMBER");
    }

    @Test
    void deletingAnEventMovesOrDeletesItsExpenses() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        join(owner, planId, c);
        UUID eventId = createEvent(b, planId, "Boat trip");
        UUID mine = createLinked(b, planId, eventId, b, b, c);
        UUID others = createLinked(c, planId, eventId, c, owner, c);

        // b (the event's creator) may delete only their own expense; c's moves to plan level.
        deleteAs(b, "/api/v1/events/" + eventId + "?deleteExpenses=true")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.deletedExpenseCount").value(1))
                .andExpect(jsonPath("$.movedExpenseCount").value(1));
        expectError(getAs(b, "/api/v1/expenses/" + mine), 404, "EXPENSE_NOT_FOUND");
        getAs(b, "/api/v1/expenses/" + others)
                .andExpect(jsonPath("$.eventId").doesNotExist())
                .andExpect(jsonPath("$.version").value(1));

        // The deletion preview counts the remaining expense.
        getAs(owner, "/api/v1/plans/" + planId + "/deletion-preview")
                .andExpect(jsonPath("$.expenseCount").value(1));
    }

    @Test
    void resendingAForeignCurrencyExpenseKeepsItsVersion() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String json = """
                {"title":"Sushi","paidBy":"%s","original":{"amountMinor":3000,"currency":"JPY"},
                 "fx":{"rate":"0.0062","source":"SUGGESTED","asOf":"2026-12-13T09:00:00.123456789Z"},
                 "splitType":"EQUAL","participants":[{"userId":"%s"}]}""".formatted(owner.id(), owner.id());
        String body = createExpense(owner, planId, json).andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        String url = "/api/v1/expenses/" + JsonPath.read(body, "$.id");

        // Same rate written differently, same asOf with nanoseconds: still the same snapshot.
        patchAs(owner, url, withVersion(json.replace("\"0.0062\"", "\"0.00620000\""), 0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.version").value(0));
        patchAs(owner, url, withVersion(json.replace("\"0.0062\"", "\"0.0063\""), 0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.amount.amountMinor").value(1890))
                .andExpect(jsonPath("$.version").value(1));
    }

    @Test
    void deletingAnEventMovesExpensesThatInvolveFormerMembers() throws Exception {
        TestUser owner = newUser();
        TestUser leaver = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, leaver);
        UUID eventId = createEvent(owner, planId, "Museum");
        UUID expenseId = createLinked(leaver, planId, eventId, leaver, leaver);
        postAs(leaver, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        deleteAs(owner, "/api/v1/events/" + eventId + "?deleteExpenses=true")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.deletedExpenseCount").value(0))
                .andExpect(jsonPath("$.movedExpenseCount").value(1));
        getAs(owner, "/api/v1/expenses/" + expenseId).andExpect(jsonPath("$.eventId").doesNotExist());
    }

    @Test
    void leavingAndBeingAddedToAnExpenseNeverBothSucceed() throws Exception {
        for (int round = 0; round < 5; round++) {
            TestUser owner = newUser();
            TestUser b = newUser();
            UUID planId = createPlan(owner);
            join(owner, planId, b);

            List<Integer> statuses = inParallel(List.<Callable<Integer>>of(
                    () -> createExpense(owner, planId, equalJson("Taxi", owner, 1000, owner, b))
                            .andReturn().getResponse().getStatus(),
                    () -> postAs(b, "/api/v1/plans/" + planId + "/leave", null)
                            .andReturn().getResponse().getStatus()));

            // Either the expense came first (b now owes: may not leave) or b left first (b may not be added).
            assertThat(statuses).isIn(List.of(201, 409), List.of(422, 204));
        }
    }

    @Test
    void receiptsAreAttachedReplacedAndSigned() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);
        UUID first = upload(b, "RECEIPT");

        expectError(createExpense(owner, planId, withReceipt(equalJson("Taxi", owner, 1000, owner, b), first)), 404,
                "MEDIA_NOT_FOUND");   // someone else's upload
        String body = createExpense(b, planId, withReceipt(equalJson("Taxi", b, 1000, owner, b), first))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.receiptUrl").isNotEmpty())
                .andReturn().getResponse().getContentAsString();
        String url = "/api/v1/expenses/" + JsonPath.read(body, "$.id");
        String firstKey = jdbc.queryForObject("SELECT object_key FROM media_objects WHERE id = ?", String.class, first);

        UUID second = upload(b, "RECEIPT");
        patchAs(b, url, withVersion(withReceipt(equalJson("Taxi", b, 1000, owner, b), second), 0))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.receiptUrl").isNotEmpty())
                .andExpect(jsonPath("$.version").value(1));
        assertThat(jdbc.queryForObject("SELECT count(*) FROM media_deletions WHERE object_key = ?", Long.class,
                firstKey)).isOne();

        // Someone else editing the title echoes the receipt id from the detail: the receipt stays.
        String detail = getAs(owner, url).andExpect(jsonPath("$.receiptMediaId").value(second.toString()))
                .andReturn().getResponse().getContentAsString();
        patchAs(owner, url, withVersion(withReceipt(equalJson("Cab", b, 1000, owner, b),
                        UUID.fromString(JsonPath.read(detail, "$.receiptMediaId"))), 1))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("Cab"))
                .andExpect(jsonPath("$.receiptMediaId").value(second.toString()))
                .andExpect(jsonPath("$.receiptUrl").isNotEmpty());

        patchAs(b, url, withVersion(equalJson("Cab", b, 1000, owner, b), 2))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.receiptMediaId").doesNotExist())
                .andExpect(jsonPath("$.receiptUrl").doesNotExist());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, second))
                .isZero();

        // Deleting an expense releases its receipt (expenses cannot be restored).
        UUID third = upload(b, "RECEIPT");
        patchAs(b, url, withVersion(withReceipt(equalJson("Cab", b, 1200, owner, b), third), 3))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.version").value(4));   // amount + receipt in one request: one bump
        deleteAs(b, url).andExpect(status().isNoContent());
        assertThat(jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, third))
                .isZero();
    }

    private static String withReceipt(String json, UUID mediaId) {
        return json.replaceFirst("\\{", "{\"receiptMediaId\":\"" + mediaId + "\",");
    }

    private UUID createLinked(TestUser actor, UUID planId, UUID eventId, TestUser payer, TestUser... participants)
            throws Exception {
        String body = createExpense(actor, planId, withEvent(equalJson("Tickets", payer, 1000, participants), eventId))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }

    private UUID createEvent(TestUser user, UUID planId, String title) throws Exception {
        String body = postAs(user, "/api/v1/plans/" + planId + "/events", "{\"title\":\"" + title + "\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }

    private static String withEvent(String json, UUID eventId) {
        return json.replaceFirst("\\{", "{\"eventId\":\"" + eventId + "\",");
    }

    private static String withVersion(String json, long version) {
        return json.replaceFirst("\\{", "{\"version\":" + version + ",");
    }
}
