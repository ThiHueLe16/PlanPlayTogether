package com.planplaytogether.expense.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.ResultActions;

class SettlementControllerIT extends ExpenseApiTestSupport {

    @Test
    void theDebtorPaysAndTheCreditorConfirms() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);   // b owes a 500

        String created = createSettlement(b, planId, settlementJson(a, 200, "EUR", upload(b, "PROOF"),
                "\"note\":\"PayPal  \","))
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.from.id").value(b.id().toString()))
                .andExpect(jsonPath("$.to.id").value(a.id().toString()))
                .andExpect(jsonPath("$.amount.amountMinor").value(200))
                .andExpect(jsonPath("$.amount.currency").value("EUR"))
                .andExpect(jsonPath("$.proofUrl").isNotEmpty())
                .andExpect(jsonPath("$.note").value("PayPal"))
                .andExpect(jsonPath("$.status").value("PENDING_CONFIRMATION"))
                .andExpect(jsonPath("$.rejectReason").doesNotExist())
                .andExpect(jsonPath("$.decidedAt").doesNotExist())
                .andExpect(jsonPath("$.version").value(0))
                .andReturn().getResponse().getContentAsString();
        String id = JsonPath.read(created, "$.id");

        // Pending: shown, but the balance only changes on confirmation.
        getAs(a, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.members[0].net.amountMinor").value(500))
                .andExpect(jsonPath("$.me.members[0].pendingSettlementId").value(id));

        decide(a, id, "confirm", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CONFIRMED"))
                .andExpect(jsonPath("$.decidedAt").isNotEmpty())
                .andExpect(jsonPath("$.version").value(1));
        getAs(b, "/api/v1/plans/" + planId + "/balances")
                .andExpect(jsonPath("$.me.net.amountMinor").value(-300))
                .andExpect(jsonPath("$.me.members[0].pendingSettlementId").doesNotExist());
        getAs(b, "/api/v1/plans/" + planId + "/balances/with/" + a.id())
                .andExpect(jsonPath("$.items[?(@.type == 'SETTLEMENT')].title").value("PayPal"))
                .andExpect(jsonPath("$.items[?(@.type == 'SETTLEMENT')].effect.amountMinor").value(200));

        // Paying the rest settles the pair, so b may leave.
        expectError(postAs(b, "/api/v1/plans/" + planId + "/leave", null), 409, "MEMBER_HAS_OPEN_BALANCE");
        String rest = JsonPath.read(createSettlement(b, planId, settlementJson(a, 300, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");
        decide(a, rest, "confirm", null).andExpect(status().isOk());
        postAs(b, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        getAs(a, "/api/v1/plans/" + planId + "/settlements")
                .andExpect(jsonPath("$.items[0].from.isFormerMember").value(true));
    }

    @Test
    void creationIsCheckedAgainstTheBalance() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);

        createSettlement(b, planId, settlementJson(a, 501, "EUR", upload(b, "PROOF"), ""))
                .andExpect(status().is(422))
                .andExpect(jsonPath("$.code").value("SETTLEMENT_EXCEEDS_BALANCE"))
                .andExpect(jsonPath("$.details.owedMinor").value(500));
        // The creditor owes nothing.
        expectError(createSettlement(a, planId, settlementJson(b, 100, "EUR", upload(a, "PROOF"), "")), 422,
                "SETTLEMENT_EXCEEDS_BALANCE");
        expectError(createSettlement(b, planId, settlementJson(a, 100, "USD", upload(b, "PROOF"), "")), 422,
                "CURRENCY_MISMATCH");
        expectFieldError(createSettlement(b, planId, settlementJson(a, 100, "XXX", upload(b, "PROOF"), "")),
                "amount.currency");
        expectFieldError(createSettlement(b, planId, settlementJson(a, 0, "EUR", upload(b, "PROOF"), "")),
                "amount.amountMinor");
        expectFieldError(createSettlement(b, planId, settlementJson(b, 100, "EUR", upload(b, "PROOF"), "")),
                "toUserId");
        expectError(createSettlement(b, planId, settlementJson(outsider, 100, "EUR", upload(b, "PROOF"), "")), 422,
                "PARTICIPANT_NOT_MEMBER");
        expectError(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(a, "PROOF"), "")), 404,
                "MEDIA_NOT_FOUND");
        expectError(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "RECEIPT"), "")), 404,
                "MEDIA_NOT_FOUND");
        expectError(createSettlement(b, planId, settlementJson(a, 100, "EUR", uploadOnly(b, "PROOF", PNG), "")), 422,
                "MEDIA_NOT_READY");
        expectFieldError(createSettlement(b, planId, """
                {"toUserId":"%s","amount":{"amountMinor":100,"currency":"EUR"}}""".formatted(a.id())), "proofMediaId");
        expectFieldError(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""), null),
                "Idempotency-Key");
        expectError(createSettlement(outsider, planId, settlementJson(a, 100, "EUR", upload(outsider, "PROOF"), "")),
                403, "NOT_PLAN_MEMBER");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM settlements WHERE plan_id = ?", Long.class, planId))
                .isZero();
    }

    @Test
    void onlyOneSettlementPerPairMayBePending() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);
        String first = JsonPath.read(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");

        createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""))
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("SETTLEMENT_ALREADY_PENDING"))
                .andExpect(jsonPath("$.details.settlementId").value(first));

        decide(a, first, "reject", "{\"reason\":\"Not on my account\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("REJECTED"))
                .andExpect(jsonPath("$.rejectReason").value("Not on my account"));
        createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""))
                .andExpect(status().isCreated());
    }

    @Test
    void concurrentRequestsForOnePairCreateOneSettlement() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);
        List<String> bodies = List.of(settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""),
                settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""),
                settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""));

        List<Callable<String>> calls = new ArrayList<>();
        for (String body : bodies) {
            calls.add(() -> {
                var response = createSettlement(b, planId, body).andReturn().getResponse();
                return response.getStatus() + " " + response.getContentAsString();
            });
        }
        List<String> answers = inParallel(calls);

        UUID created = jdbc.queryForObject("SELECT id FROM settlements WHERE plan_id = ?", UUID.class, planId);
        assertThat(answers).filteredOn(r -> r.startsWith("201 ")).hasSize(1);
        assertThat(answers).filteredOn(r -> !r.startsWith("201 "))
                .hasSize(2)
                .allSatisfy(r -> assertThat(r).startsWith("409 ").contains("SETTLEMENT_ALREADY_PENDING")
                        .contains("\"settlementId\":\"" + created + "\""));
    }

    @Test
    void aDebtIsNeverPaidTwiceWhenConfirmAndCreateRace() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);   // b owes a 500
        for (int round = 0; round < 5; round++) {
            String pending = JsonPath.read(createSettlement(b, planId,
                    settlementJson(a, 100, "EUR", upload(b, "PROOF"), "")).andReturn().getResponse()
                    .getContentAsString(), "$.id");
            UUID proof = upload(b, "PROOF");
            long owed = 500 - 100L * round;
            List<Callable<Integer>> race = List.of(
                    () -> decide(a, pending, "confirm", null).andReturn().getResponse().getStatus(),
                    () -> createSettlement(b, planId, settlementJson(a, owed, "EUR", proof, ""))
                            .andReturn().getResponse().getStatus());
            List<Integer> statuses = inParallel(race);

            assertThat(statuses.get(0)).isEqualTo(200);
            assertThat(statuses.get(1)).isIn(409, 422);   // already pending, or now exceeds the smaller debt
        }
        getAs(b, "/api/v1/plans/" + planId + "/balances").andExpect(jsonPath("$.me.net.amountMinor").value(0));
    }

    @Test
    void aPartyCannotLeaveWhileASettlementIsPending() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        UUID expense = equalExpense(planId, a, 1000, a, b);
        String id = JsonPath.read(createSettlement(b, planId, settlementJson(a, 500, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");
        deleteAs(a, "/api/v1/expenses/" + expense).andExpect(status().isNoContent());   // balance is 0 now

        postAs(b, "/api/v1/plans/" + planId + "/leave", null)
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("MEMBER_HAS_OPEN_BALANCE"))
                .andExpect(jsonPath("$.details.balances[0].with.id").value(a.id().toString()))
                .andExpect(jsonPath("$.details.balances[0].net.amountMinor").value(0))
                .andExpect(jsonPath("$.details.balances[0].pendingSettlementId").value(id));
        expectError(deleteAs(a, "/api/v1/plans/" + planId + "/members/" + b.id()), 409, "MEMBER_HAS_OPEN_BALANCE");

        decide(b, id, "cancel", null).andExpect(status().isOk());
        postAs(b, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
    }

    @Test
    void textLimitsAndDecisionMetadata() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);
        String tooLong = "x".repeat(501);
        expectFieldError(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"),
                "\"note\":\"" + tooLong + "\",")), "note");
        String id = JsonPath.read(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"),
                "\"note\":\"" + "x".repeat(500) + "\",")).andReturn().getResponse().getContentAsString(), "$.id");

        expectError(decide(outsider, id, "reject", "{\"reason\":\"\"}"), 403, "NOT_PLAN_MEMBER");
        expectFieldError(decide(a, id, "reject", "{\"reason\":\"" + tooLong + "\"}"), "reason");
        decide(a, id, "reject", "{\"reason\":\"Wrong account\"}")
                .andExpect(jsonPath("$.version").value(1))
                .andExpect(jsonPath("$.decidedAt").isNotEmpty());

        String cancelled = JsonPath.read(createSettlement(b, planId,
                settlementJson(a, 100, "EUR", upload(b, "PROOF"), "")).andReturn().getResponse()
                .getContentAsString(), "$.id");
        decide(b, cancelled, "cancel", null)
                .andExpect(jsonPath("$.version").value(1))
                .andExpect(jsonPath("$.decidedAt").isNotEmpty());
    }

    @Test
    void onlyTheRightPartyMayDecideAndOnlyOnce() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        join(a, planId, c);
        equalExpense(planId, a, 1000, a, b);
        String id = JsonPath.read(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");

        expectError(decide(b, id, "confirm", null), 403, "FORBIDDEN");
        expectError(decide(c, id, "confirm", null), 403, "FORBIDDEN");
        expectError(decide(a, id, "cancel", null), 403, "FORBIDDEN");
        expectError(decide(outsider, id, "confirm", null), 403, "NOT_PLAN_MEMBER");
        expectFieldError(decide(a, id, "reject", "{\"reason\":\"  \"}"), "reason");
        expectError(decide(a, UUID.randomUUID().toString(), "confirm", null), 404, "SETTLEMENT_NOT_FOUND");

        decide(b, id, "cancel", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("CANCELLED"))
                .andExpect(jsonPath("$.rejectReason").doesNotExist());
        expectError(decide(b, id, "cancel", null), 409, "INVALID_SETTLEMENT_TRANSITION");
        expectError(decide(a, id, "confirm", null), 409, "INVALID_SETTLEMENT_TRANSITION");
        // Wrong party still learns nothing about the state.
        expectError(decide(c, id, "confirm", null), 403, "FORBIDDEN");
    }

    @Test
    void confirmIsIdempotent() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        equalExpense(planId, a, 1000, a, b);
        String id = JsonPath.read(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");

        decide(a, id, "confirm", null, "confirm-1").andExpect(status().isOk());
        decide(a, id, "confirm", null, "confirm-1")
                .andExpect(status().isOk())
                .andExpect(header().string("Idempotent-Replayed", "true"))
                .andExpect(jsonPath("$.status").value("CONFIRMED"));
        expectError(decide(a, id, "confirm", null, "confirm-2"), 409, "INVALID_SETTLEMENT_TRANSITION");
        getAs(a, "/api/v1/plans/" + planId + "/balances").andExpect(jsonPath("$.me.net.amountMinor").value(400));
    }

    @Test
    void listIsPagedAndFilteredByStatus() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        join(a, planId, c);
        equalExpense(planId, a, 900, a, b, c);
        String first = JsonPath.read(createSettlement(b, planId, settlementJson(a, 100, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");
        decide(a, first, "confirm", null).andExpect(status().isOk());
        String second = JsonPath.read(createSettlement(b, planId, settlementJson(a, 50, "EUR", upload(b, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");
        String third = JsonPath.read(createSettlement(c, planId, settlementJson(a, 70, "EUR", upload(c, "PROOF"), ""))
                .andReturn().getResponse().getContentAsString(), "$.id");

        String page = getAs(c, "/api/v1/plans/" + planId + "/settlements?limit=2")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[*].id").value(contains(third, second)))
                .andExpect(jsonPath("$.nextCursor").isNotEmpty())
                .andReturn().getResponse().getContentAsString();
        getAs(c, "/api/v1/plans/" + planId + "/settlements?limit=2&cursor=" + JsonPath.read(page, "$.nextCursor"))
                .andExpect(jsonPath("$.items[*].id").value(contains(first)))
                .andExpect(jsonPath("$.nextCursor").doesNotExist());
        getAs(a, "/api/v1/plans/" + planId + "/settlements?status=PENDING_CONFIRMATION")
                .andExpect(jsonPath("$.items", hasSize(2)));
        getAs(a, "/api/v1/plans/" + planId + "/settlements?status=CONFIRMED")
                .andExpect(jsonPath("$.items[*].id").value(contains(first)));

        expectError(getAs(a, "/api/v1/plans/" + planId + "/settlements?status=PAID"), 400, "VALIDATION_FAILED");
        expectFieldError(getAs(a, "/api/v1/plans/" + planId + "/settlements?limit=0"), "limit");
        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/settlements"), 403, "NOT_PLAN_MEMBER");
    }

    private ResultActions createSettlement(TestUser user, UUID planId, String json) throws Exception {
        return createSettlement(user, planId, json, UUID.randomUUID().toString());
    }

    private ResultActions createSettlement(TestUser user, UUID planId, String json, String key) throws Exception {
        var request = post("/api/v1/plans/" + planId + "/settlements")
                .header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json);
        if (key != null) {
            request.header("Idempotency-Key", key);
        }
        return mvc.perform(request);
    }

    private ResultActions decide(TestUser user, String settlementId, String action, String json) throws Exception {
        return decide(user, settlementId, action, json, UUID.randomUUID().toString());
    }

    private ResultActions decide(TestUser user, String settlementId, String action, String json, String key)
            throws Exception {
        var request = post("/api/v1/settlements/" + settlementId + "/" + action)
                .header("Authorization", "Bearer " + user.token())
                .header("Idempotency-Key", key);
        if (json != null) {
            request.contentType(MediaType.APPLICATION_JSON).content(json);
        }
        return mvc.perform(request);
    }

    private static String settlementJson(TestUser to, long amountMinor, String currency, UUID proofMediaId,
            String extra) {
        return """
                {%s"toUserId":"%s","amount":{"amountMinor":%d,"currency":"%s"},"proofMediaId":"%s"}"""
                .formatted(extra, to.id(), amountMinor, currency, proofMediaId);
    }
}
