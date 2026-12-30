package com.planplaytogether.expense.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.List;
import java.util.UUID;
import org.hamcrest.Matcher;
import org.junit.jupiter.api.Test;
import org.springframework.test.web.servlet.ResultActions;
import org.springframework.test.web.servlet.ResultMatcher;
import org.springframework.test.web.servlet.result.JsonPathResultMatchers;

class SpendingControllerIT extends ExpenseApiTestSupport {

    @Test
    void totalAndEachPersonsPartPaidAndStillOpen() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        TestUser d = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        join(a, planId, c);
        join(a, planId, d);
        equalExpense(planId, a, 900, a, b, c);   // b and c each owe a 300
        equalExpense(planId, b, 400, a, b);      // a owes b 200 → b owes a 100
        UUID deleted = equalExpense(planId, a, 1000, a, b);
        deleteAs(a, "/api/v1/expenses/" + deleted).andExpect(status().isNoContent());
        settlement(planId, c, a, 100, "CONFIRMED");             // c still owes a 200
        settlement(planId, b, a, 50, "PENDING_CONFIRMATION");   // doesn't count yet
        settlement(planId, c, a, 30, "REJECTED");               // never counts
        TestUser[] everyone = canonical(a, b, c, d);

        ResultActions result = getAs(b, "/api/v1/plans/" + planId + "/spending")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.currency").value("EUR"))
                .andExpect(jsonPath("$.total.amountMinor").value(1300))
                .andExpect(jsonPath("$.total.currency").value("EUR"))
                .andExpect(jsonPath("$.members[*].user.id").value(contains(everyone[0].id().toString(),
                        everyone[1].id().toString(), everyone[2].id().toString(), everyone[3].id().toString())));

        expectPerson(result, a, 500, 900, 0, 100, 800, 0, 300);
        expectPerson(result, b, 500, 400, 0, 0, 400, 100, 0);
        expectPerson(result, c, 300, 0, 100, 0, 100, 200, 0);
        expectPerson(result, d, 0, 0, 0, 0, 0, 0, 0);
        result.andExpect(person(b, "owes[0].person.id").value(a.id().toString()))
                .andExpect(person(b, "owes[0].amount.amountMinor").value(100))
                .andExpect(person(a, "owedBy", hasSize(2)))
                .andExpect(person(a, "owedBy[?(@.person.id == '%s')].amount.amountMinor".formatted(c.id())).value(200))
                .andExpect(person(d, "owes", hasSize(0)))
                .andExpect(person(d, "owedBy", hasSize(0)));
    }

    @Test
    void formerMembersStayInTheirPartOfTheSpending() throws Exception {
        TestUser a = newUser();
        TestUser e = newUser();
        UUID planId = createPlan(a);
        join(a, planId, e);
        equalExpense(planId, a, 600, a, e);
        settlement(planId, e, a, 300, "CONFIRMED");
        postAs(e, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        ResultActions result = getAs(a, "/api/v1/plans/" + planId + "/spending")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.total.amountMinor").value(600))
                .andExpect(jsonPath("$.members", hasSize(2)))
                .andExpect(person(e, "user.isFormerMember").value(true));
        expectPerson(result, e, 300, 0, 300, 0, 300, 0, 0);
        expectPerson(result, a, 300, 600, 0, 300, 300, 0, 0);
    }

    @Test
    void onlyThisPlansMoneyCountsAndTheTotalIsEveryonesParts() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        UUID otherPlan = createPlan(a);
        join(a, planId, b);
        join(a, otherPlan, b);
        equalExpense(planId, a, 1001, a, b);       // 501 / 500 (remainder to the first by user id)
        equalExpense(otherPlan, b, 9000, a, b);    // another plan: must not leak in
        settlement(otherPlan, a, b, 4000, "CONFIRMED");
        settlement(planId, b, a, 200, "CANCELLED");

        String body = getAs(a, "/api/v1/plans/" + planId + "/spending")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.total.amountMinor").value(1001))
                .andExpect(jsonPath("$.members[*].paymentsSent.amountMinor").value(contains(0, 0)))
                .andExpect(jsonPath("$.members[*].paymentsReceived.amountMinor").value(contains(0, 0)))
                .andReturn().getResponse().getContentAsString();
        List<Integer> shares = JsonPath.read(body, "$.members[*].share.amountMinor");
        assertThat(shares.stream().mapToInt(Integer::intValue).sum()).isEqualTo(1001);
    }

    @Test
    void anExpenseDeletedAfterBeingPaidBackIsOwedBack() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        UUID expense = equalExpense(planId, a, 1000, a, b);
        settlement(planId, b, a, 500, "CONFIRMED");
        deleteAs(a, "/api/v1/expenses/" + expense).andExpect(status().isNoContent());

        ResultActions result = getAs(a, "/api/v1/plans/" + planId + "/spending")
                .andExpect(jsonPath("$.total.amountMinor").value(0))
                .andExpect(person(a, "paidSoFar.amountMinor").value(-500))
                .andExpect(person(a, "owes[0].person.id").value(b.id().toString()));
        expectPerson(result, a, 0, 0, 0, 500, -500, 500, 0);
        expectPerson(result, b, 0, 0, 500, 0, 500, 0, 500);
    }

    @Test
    void someoneWhoLeftCanNoLongerSeeIt() throws Exception {
        TestUser a = newUser();
        TestUser d = newUser();
        UUID planId = createPlan(a);
        join(a, planId, d);
        postAs(d, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        expectError(getAs(d, "/api/v1/plans/" + planId + "/spending"), 403, "NOT_PLAN_MEMBER");
    }

    @Test
    void emptyPlanAndAccess() throws Exception {
        TestUser a = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);

        getAs(a, "/api/v1/plans/" + planId + "/spending")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.total.amountMinor").value(0))
                .andExpect(jsonPath("$.members", hasSize(1)))
                .andExpect(jsonPath("$.members[0].user.id").value(a.id().toString()))
                .andExpect(jsonPath("$.members[0].share.amountMinor").value(0));
        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/spending"), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(a, "/api/v1/plans/" + UUID.randomUUID() + "/spending"), 404, "PLAN_NOT_FOUND");
    }

    /** Amounts as {@code int}: small JSON numbers are read back as Integer. */
    private static void expectPerson(ResultActions result, TestUser user, int share, int paidForExpenses,
            int paymentsSent, int paymentsReceived, int paidSoFar, int stillToPay, int toGetBack)
            throws Exception {
        result.andExpect(person(user, "share.amountMinor").value(share))
                .andExpect(person(user, "paidForExpenses.amountMinor").value(paidForExpenses))
                .andExpect(person(user, "paymentsSent.amountMinor").value(paymentsSent))
                .andExpect(person(user, "paymentsReceived.amountMinor").value(paymentsReceived))
                .andExpect(person(user, "paidSoFar.amountMinor").value(paidSoFar))
                .andExpect(person(user, "stillToPay.amountMinor").value(stillToPay))
                .andExpect(person(user, "toGetBack.amountMinor").value(toGetBack));
    }

    /** One value in one person's entry (a one-element filter result is compared as that element). */
    private static JsonPathResultMatchers person(TestUser user, String path) {
        return jsonPath("$.members[?(@.user.id == '%s')].%s".formatted(user.id(), path));
    }

    /** The elements of one list in one person's entry. */
    private static ResultMatcher person(TestUser user, String list, Matcher<? super List<?>> matcher) {
        return jsonPath("$.members[?(@.user.id == '%s')].%s[*]".formatted(user.id(), list), matcher);
    }

    /** Settlements need a proof upload: insert one with a proof media row (as in BalanceControllerIT). */
    private UUID settlement(UUID planId, TestUser from, TestUser to, long amountMinor, String status) {
        UUID mediaId = UUID.randomUUID();
        jdbc.update("""
                INSERT INTO media_objects (id, owner_id, plan_id, kind, object_key, content_type, size_bytes, status,
                                           attached_at)
                VALUES (?, ?, ?, 'PROOF', ?, 'image/png', 1, 'READY', now())""",
                mediaId, from.id(), planId, "proofs/" + mediaId);
        UUID id = UUID.randomUUID();
        jdbc.update("""
                INSERT INTO settlements (id, plan_id, from_user, to_user, amount_minor, currency, proof_media_id,
                                         status, reject_reason, decided_at)
                VALUES (?, ?, ?, ?, ?, 'EUR', ?, ?, ?, CASE WHEN ? = 'PENDING_CONFIRMATION' THEN NULL ELSE now() END)""",
                id, planId, from.id(), to.id(), amountMinor, mediaId, status,
                "REJECTED".equals(status) ? "wrong amount" : null, status);
        return id;
    }
}
