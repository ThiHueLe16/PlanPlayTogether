package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.hamcrest.Matchers.contains;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** {@code /plans} create, list, detail, edit (contract §6). */
class PlanControllerIT extends ApiTestSupport {

    // ---------------------------------------------------------------- create

    @Test
    void createReturnsDetailWithCreatorAsOwner() throws Exception {
        TestUser anna = newUser();
        postAs(anna, "/api/v1/plans", """
                {"title":"  Munich Weekend ","description":"Beer & pretzels","destination":"Munich",
                 "startDate":"2026-12-12","endDate":"2026-12-14","currency":"EUR"}""")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.title").value("Munich Weekend"))
                .andExpect(jsonPath("$.description").value("Beer & pretzels"))
                .andExpect(jsonPath("$.currency").value("EUR"))
                .andExpect(jsonPath("$.days").value(contains("2026-12-12", "2026-12-13", "2026-12-14")))
                .andExpect(jsonPath("$.myRole").value("OWNER"))
                .andExpect(jsonPath("$.memberCount").value(1))
                .andExpect(jsonPath("$.memberAvatars[0].id").value(anna.id().toString()))
                .andExpect(jsonPath("$.memberAvatars[0].isFormerMember").value(false))
                .andExpect(jsonPath("$.memberAvatars[0].email").doesNotExist())
                .andExpect(jsonPath("$.createdBy.id").value(anna.id().toString()))
                .andExpect(jsonPath("$.unreadCount").value(0))
                .andExpect(jsonPath("$.myNetBalance.amountMinor").value(0))
                .andExpect(jsonPath("$.myNetBalance.currency").value("EUR"))
                .andExpect(jsonPath("$.myNetBalance.zero").doesNotExist())
                .andExpect(jsonPath("$.coverUrl").doesNotExist())
                .andExpect(jsonPath("$.version").value(0));
    }

    @Test
    void createValidatesFields() throws Exception {
        TestUser anna = newUser();
        expectFieldError(createWith(anna, "\"title\":\"   \""), "title");
        expectFieldError(createWith(anna, "\"title\":\"Trip\\u202E\""), "title");
        expectFieldError(createWith(anna, "\"endDate\":\"2026-12-11\""), "endDate");
        expectFieldError(createWith(anna, "\"endDate\":\"2027-12-13\""), "endDate");   // 366 days later
        expectFieldError(createWith(anna, "\"currency\":\"XXX\""), "currency");
        expectFieldError(createWith(anna, "\"currency\":\"eur\""), "currency");
        expectFieldError(postAs(anna, "/api/v1/plans",
                "{\"title\":\"Trip\",\"endDate\":\"2026-12-14\",\"currency\":\"EUR\"}"), "startDate");
    }

    @Test
    void createAcceptsAZeroDecimalCurrencyAndAFullYear() throws Exception {
        createWith(newUser(), "\"currency\":\"JPY\",\"endDate\":\"2027-12-12\"")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.myNetBalance.currency").value("JPY"))
                .andExpect(jsonPath("$.days.length()").value(366));
    }

    // ---------------------------------------------------------------- list

    @Test
    void myPlansArePagedNewestJoinedFirst() throws Exception {
        TestUser anna = newUser();
        UUID first = createPlan(anna, "First");
        UUID second = createPlan(anna, "Second");
        UUID third = createPlan(anna, "Third");
        createPlan(newUser(), "Someone else's");

        String page1 = getAs(anna, "/api/v1/plans?limit=2")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(2))
                .andExpect(jsonPath("$.items[0].id").value(third.toString()))
                .andExpect(jsonPath("$.items[1].id").value(second.toString()))
                .andExpect(jsonPath("$.items[0].memberCount").value(1))
                .andExpect(jsonPath("$.nextCursor").isString())
                .andReturn().getResponse().getContentAsString();

        getAs(anna, "/api/v1/plans?limit=2&cursor=" + JsonPath.read(page1, "$.nextCursor"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(1))
                .andExpect(jsonPath("$.items[0].id").value(first.toString()))
                .andExpect(jsonPath("$.nextCursor").doesNotExist());
    }

    @Test
    void listParametersAreValidated() throws Exception {
        TestUser anna = newUser();
        expectFieldError(getAs(anna, "/api/v1/plans?cursor=not-a-cursor"), "cursor");
        expectError(getAs(anna, "/api/v1/plans?limit=0"), 400, "VALIDATION_FAILED");
        expectError(getAs(anna, "/api/v1/plans?limit=101"), 400, "VALIDATION_FAILED");
        getAs(anna, "/api/v1/plans")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items.length()").value(0))
                .andExpect(jsonPath("$.nextCursor").doesNotExist());
    }

    // ---------------------------------------------------------------- detail / access

    @Test
    void detailIsForActiveMembersOnly() throws Exception {
        TestUser anna = newUser();
        UUID planId = createPlan(anna);

        getAs(anna, "/api/v1/plans/" + planId).andExpect(status().isOk());
        expectError(getAs(newUser(), "/api/v1/plans/" + planId), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(anna, "/api/v1/plans/" + UUID.randomUUID()), 404, "PLAN_NOT_FOUND");
        expectError(getAs(anna, "/api/v1/plans/not-a-uuid"), 400, "VALIDATION_FAILED");
    }

    // ---------------------------------------------------------------- edit

    @Test
    void ownerEditsWithPatchSemanticsAndVersion() throws Exception {
        TestUser anna = newUser();
        UUID planId = createPlan(anna);

        patchAs(anna, "/api/v1/plans/" + planId,
                "{\"title\":\"Munich Long Weekend\",\"destination\":null,\"endDate\":\"2026-12-15\",\"version\":0}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.title").value("Munich Long Weekend"))
                .andExpect(jsonPath("$.destination").doesNotExist())
                .andExpect(jsonPath("$.startDate").value("2026-12-12"))   // absent → unchanged
                .andExpect(jsonPath("$.days.length()").value(4))
                .andExpect(jsonPath("$.version").value(1));

        patchAs(anna, "/api/v1/plans/" + planId, "{\"title\":\"Stale\",\"version\":0}")
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("VERSION_CONFLICT"))
                .andExpect(jsonPath("$.details.currentVersion").value(1));
    }

    @Test
    void editRules() throws Exception {
        TestUser anna = newUser();
        UUID planId = createPlan(anna);
        String url = "/api/v1/plans/" + planId;

        expectFieldError(patchAs(anna, url, "{\"title\":\"Trip\"}"), "version");
        expectFieldError(patchAs(anna, url, "{\"title\":null,\"version\":0}"), "title");
        expectFieldError(patchAs(anna, url, "{\"currency\":null,\"version\":0}"), "currency");
        expectFieldError(patchAs(anna, url, "{\"endDate\":\"2026-12-01\",\"version\":0}"), "endDate");
        expectFieldError(patchAs(anna, url, "{\"currency\":\"ZZZ\",\"version\":0}"), "currency");
    }

    @Test
    void onlyTheOwnerEdits() throws Exception {
        TestUser anna = newUser();
        TestUser ben = newUser();
        UUID planId = createPlan(anna);
        join(anna, planId, ben);

        expectError(patchAs(ben, "/api/v1/plans/" + planId, "{\"title\":\"Mine\",\"version\":0}"), 403, "FORBIDDEN");
        expectError(patchAs(newUser(), "/api/v1/plans/" + planId, "{\"title\":\"Mine\",\"version\":0}"),
                403, "NOT_PLAN_MEMBER");
    }

    @Test
    void currencyIsLockedOnceAnExpenseExists() throws Exception {
        TestUser anna = newUser();
        UUID planId = createPlan(anna);

        patchAs(anna, "/api/v1/plans/" + planId, "{\"currency\":\"USD\",\"version\":0}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.currency").value("USD"));

        jdbc.update("INSERT INTO expenses (id, plan_id, title, paid_by, original_amount_minor, original_currency, "
                + "fx_rate, fx_rate_source, amount_minor, currency, split_type, created_by, deleted_at) "
                + "VALUES (?, ?, 'Taxi', ?, 1000, 'USD', 1, 'NONE', 1000, 'USD', 'EQUAL', ?, now())",
                UUID.randomUUID(), planId, anna.id(), anna.id());   // even a soft-deleted expense locks it

        expectError(patchAs(anna, "/api/v1/plans/" + planId, "{\"currency\":\"EUR\",\"version\":1}"),
                409, "PLAN_CURRENCY_LOCKED");
        patchAs(anna, "/api/v1/plans/" + planId, "{\"title\":\"Still editable\",\"version\":1}")
                .andExpect(status().isOk());
    }

    @Test
    void plansNeedAToken() throws Exception {
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get("/api/v1/plans"))
                .andExpect(status().isUnauthorized());
    }

    // ---------------------------------------------------------------- helpers

    private org.springframework.test.web.servlet.ResultActions createWith(TestUser user, String override)
            throws Exception {
        String base = "\"title\":\"Trip\",\"startDate\":\"2026-12-12\",\"endDate\":\"2026-12-14\",\"currency\":\"EUR\"";
        String key = override.substring(0, override.indexOf(':'));
        List<String> fields = new java.util.ArrayList<>(List.of(base.split(",(?=\")")));
        fields.removeIf(field -> field.startsWith(key));
        fields.add(override);
        return postAs(user, "/api/v1/plans", "{" + String.join(",", fields) + "}");
    }
}
