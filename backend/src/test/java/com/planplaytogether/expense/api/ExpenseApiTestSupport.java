package com.planplaytogether.expense.api;

import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.ApiTestSupport;
import java.util.Arrays;
import java.util.UUID;
import java.util.stream.Collectors;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.ResultActions;

/** Expense helpers on top of {@link ApiTestSupport}: creating expenses with a fresh {@code Idempotency-Key}. */
public abstract class ExpenseApiTestSupport extends ApiTestSupport {

    protected ResultActions createExpense(TestUser user, UUID planId, String json) throws Exception {
        return createExpense(user, planId, json, UUID.randomUUID().toString());
    }

    protected ResultActions createExpense(TestUser user, UUID planId, String json, String idempotencyKey)
            throws Exception {
        var request = post("/api/v1/plans/" + planId + "/expenses")
                .header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json);
        if (idempotencyKey != null) {
            request.header("Idempotency-Key", idempotencyKey);
        }
        return mvc.perform(request);
    }

    /** {@code payer} paid {@code amountMinor} EUR, split equally between {@code participants}; returns the id. */
    protected UUID equalExpense(UUID planId, TestUser payer, long amountMinor, TestUser... participants)
            throws Exception {
        String body = createExpense(payer, planId, equalJson("Dinner", payer, amountMinor, participants))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }

    protected static String equalJson(String title, TestUser payer, long amountMinor, TestUser... participants) {
        return """
                {"title":"%s","paidBy":"%s","original":{"amountMinor":%d,"currency":"EUR"},
                 "splitType":"EQUAL","participants":[%s]}""".formatted(title, payer.id(), amountMinor,
                participants(participants));
    }

    protected static String withEvent(String json, UUID eventId) {
        return json.replaceFirst("\\{", "{\"eventId\":\"" + eventId + "\",");
    }

    protected static String participants(TestUser... users) {
        return Arrays.stream(users).map(u -> "{\"userId\":\"" + u.id() + "\"}").collect(Collectors.joining(","));
    }

    /** The user with the lower id in canonical (lower-case string) order first. */
    protected static TestUser[] canonical(TestUser... users) {
        TestUser[] sorted = users.clone();
        Arrays.sort(sorted, (a, b) -> a.id().toString().compareTo(b.id().toString()));
        return sorted;
    }
}
