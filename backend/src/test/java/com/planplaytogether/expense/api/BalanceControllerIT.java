package com.planplaytogether.expense.api;

import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class BalanceControllerIT extends ExpenseApiTestSupport {

    @Test
    void balancesArePairwiseAndListEveryActiveMember() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        TestUser d = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        join(a, planId, c);
        join(a, planId, d);
        equalExpense(planId, a, 900, a, b, c);   // b and c each owe a 300
        equalExpense(planId, b, 400, a, b);      // a owes b 200 → net b owes a 100
        TestUser[] others = canonical(b, c, d);

        getAs(a, "/api/v1/plans/" + planId + "/balances")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.currency").value("EUR"))
                .andExpect(jsonPath("$.me.net.amountMinor").value(400))
                .andExpect(jsonPath("$.me.totalOwedToMe.amountMinor").value(400))
                .andExpect(jsonPath("$.me.totalIOwe.amountMinor").value(0))
                .andExpect(jsonPath("$.me.members[*].user.id").value(contains(others[0].id().toString(),
                        others[1].id().toString(), others[2].id().toString())))
                .andExpect(jsonPath("$.me.members[?(@.user.id == '%s')].net.amountMinor", b.id()).value(100))
                .andExpect(jsonPath("$.me.members[?(@.user.id == '%s')].net.amountMinor", c.id()).value(300))
                .andExpect(jsonPath("$.me.members[?(@.user.id == '%s')].net.amountMinor", d.id()).value(0))
                .andExpect(jsonPath("$.me.members[0].pendingSettlementId").doesNotExist())
                .andExpect(jsonPath("$.groupPairs", hasSize(2)));

        getAs(c, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.net.amountMinor").value(-300))
                .andExpect(jsonPath("$.me.totalIOwe.amountMinor").value(300))
                .andExpect(jsonPath("$.me.members[?(@.user.id == '%s')].net.amountMinor", b.id()).value(0));

        // Leaving needs a zero balance with everyone; d has none.
        expectError(postAs(c, "/api/v1/plans/" + planId + "/leave", null), 409, "MEMBER_HAS_OPEN_BALANCE");
        postAs(d, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        // The plan list carries my overall net.
        getAs(a, "/api/v1/plans")
                .andExpect(jsonPath("$.items[?(@.id == '%s')].myNetBalance.amountMinor", planId).value(400));
    }

    @Test
    void onlyConfirmedSettlementsReduceAPair() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);   // b owes a 500
        UUID confirmed = settlement(planId, b, a, 200, "CONFIRMED");
        UUID pending = settlement(planId, b, a, 100, "PENDING_CONFIRMATION");
        settlement(planId, b, a, 300, "REJECTED");

        getAs(a, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.members[0].net.amountMinor").value(300))
                .andExpect(jsonPath("$.me.members[0].pendingSettlementId").value(pending.toString()))
                .andExpect(jsonPath("$.groupPairs[0].from.id").value(b.id().toString()))
                .andExpect(jsonPath("$.groupPairs[0].to.id").value(a.id().toString()))
                .andExpect(jsonPath("$.groupPairs[0].amount.amountMinor").value(300));

        getAs(b, "/api/v1/plans/" + planId + "/balances/with/" + a.id())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.with.id").value(a.id().toString()))
                .andExpect(jsonPath("$.net.amountMinor").value(-300))
                .andExpect(jsonPath("$.items", hasSize(2)))
                .andExpect(jsonPath("$.items[?(@.type == 'EXPENSE')].effect.amountMinor").value(-500))
                .andExpect(jsonPath("$.items[?(@.type == 'SETTLEMENT')].id").value(confirmed.toString()))
                .andExpect(jsonPath("$.items[?(@.type == 'SETTLEMENT')].effect.amountMinor").value(200));
    }

    @Test
    void pairEndpointChecksAccessAndPerson() throws Exception {
        TestUser a = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);

        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/balances"), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/balances/with/" + a.id()), 403,
                "NOT_PLAN_MEMBER");
        expectError(getAs(a, "/api/v1/plans/" + planId + "/balances/with/" + outsider.id()), 404,
                "USER_NOT_FOUND");
        expectFieldError(getAs(a, "/api/v1/plans/" + planId + "/balances/with/" + a.id()), "userId");
        getAs(a, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.net.amountMinor").value(0))
                .andExpect(jsonPath("$.me.members", hasSize(0)))
                .andExpect(jsonPath("$.groupPairs", hasSize(0)));
    }

    @Test
    void deletedExpensesNoLongerCountAnywhere() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        String event = postAs(a, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String eventId = JsonPath.read(event, "$.id");
        String expense = createExpense(a, planId, equalJson("Boat", a, 1000, a, b)
                        .replaceFirst("\\{", "{\"eventId\":\"" + eventId + "\","))
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        String expenseId = JsonPath.read(expense, "$.id");

        getAs(a, "/api/v1/plans/" + planId + "/itinerary")
                .andExpect(jsonPath("$.ideas[0].expenseTotal.amountMinor").value(1000));
        getAs(a, "/api/v1/plans/" + planId + "/balances").andExpect(jsonPath("$.me.net.amountMinor").value(500));

        deleteAs(a, "/api/v1/expenses/" + expenseId).andExpect(status().isNoContent());

        getAs(a, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.net.amountMinor").value(0))
                .andExpect(jsonPath("$.groupPairs", hasSize(0)));
        getAs(a, "/api/v1/plans/" + planId + "/balances/with/" + b.id())
                .andExpect(jsonPath("$.net.amountMinor").value(0))
                .andExpect(jsonPath("$.items", hasSize(0)));
        getAs(a, "/api/v1/plans")
                .andExpect(jsonPath("$.items[?(@.id == '%s')].myNetBalance.amountMinor", planId).value(0));
        getAs(a, "/api/v1/events/" + eventId).andExpect(jsonPath("$.expenseTotal").doesNotExist());
        postAs(b, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
    }

    /** Settlements have no endpoints yet (they need proof uploads): insert one with a proof media row. */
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
