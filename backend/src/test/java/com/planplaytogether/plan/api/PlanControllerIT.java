package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;

/** {@code /plans} create, list, detail, edit (contract §6). */
class PlanControllerIT extends ApiTestSupport {

    private static final String PLAN_JSON =
            "{\"title\":\"Trip\",\"startDate\":\"2026-12-12\",\"endDate\":\"2026-12-14\",\"currency\":\"EUR\"}";

    // ---------------------------------------------------------------- create

    @Test
    void createReturnsDetailWithCreatorAsOwner() throws Exception {
        TestUser anna = newUser();
        createPlanRequest(anna, """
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
        expectFieldError(createPlanRequest(anna,
                "{\"title\":\"Trip\",\"endDate\":\"2026-12-14\",\"currency\":\"EUR\"}"), "startDate");
    }

    @Test
    void createRequiresAnIdempotencyKey() throws Exception {
        expectFieldError(createPlanRequest(newUser(), PLAN_JSON, null), "Idempotency-Key");
    }

    @Test
    void aRetriedCreateReplaysTheFirstPlanInsteadOfMakingASecond() throws Exception {
        TestUser anna = newUser();
        String key = UUID.randomUUID().toString();
        String first = createPlanRequest(anna, PLAN_JSON, key)
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();

        createPlanRequest(anna, PLAN_JSON, key)
                .andExpect(status().isCreated())
                .andExpect(header().string("Idempotent-Replayed", "true"))
                .andExpect(jsonPath("$.id").value(JsonPath.<String>read(first, "$.id")));
        getAs(anna, "/api/v1/plans").andExpect(jsonPath("$.items", hasSize(1)));
    }

    @Test
    void aFailedCreateKeepsNothingSoItsKeyCanBeRetriedWithACorrectedBody() throws Exception {
        TestUser anna = newUser();
        String key = UUID.randomUUID().toString();
        String withUnknownCover = PLAN_JSON.replace("}", ",\"coverMediaId\":\"" + UUID.randomUUID() + "\"}");
        expectError(createPlanRequest(anna, withUnknownCover, key), 404, "MEDIA_NOT_FOUND");

        UUID cover = upload(anna, "PLAN_COVER");
        String withCover = PLAN_JSON.replace("}", ",\"coverMediaId\":\"" + cover + "\"}");
        String first = createPlanRequest(anna, withCover, key)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.coverUrl").exists())
                .andReturn().getResponse().getContentAsString();

        // The replay attaches the cover once and keeps the plan's version.
        createPlanRequest(anna, withCover, key)
                .andExpect(status().isCreated())
                .andExpect(header().string("Idempotent-Replayed", "true"))
                .andExpect(jsonPath("$.version").value(JsonPath.<Integer>read(first, "$.version")));
        getAs(anna, "/api/v1/plans").andExpect(jsonPath("$.items", hasSize(1)));
    }

    @Test
    void theSameKeyWithAnotherPlanIsRefused() throws Exception {
        TestUser anna = newUser();
        String key = UUID.randomUUID().toString();
        createPlanRequest(anna, PLAN_JSON, key).andExpect(status().isCreated());

        expectError(createPlanRequest(anna, PLAN_JSON.replace("Trip", "Other trip"), key), 422,
                "IDEMPOTENCY_KEY_REUSED");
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

    // ---------------------------------------------------------------- cover

    @Test
    void coverIsSetOnCreateAndShownInDetailAndList() throws Exception {
        TestUser anna = newUser();
        UUID cover = upload(anna, "PLAN_COVER");
        String created = createWith(anna, "\"coverMediaId\":\"" + cover + "\"")
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.coverUrl").isString())
                .andExpect(jsonPath("$.version").value(0))
                .andReturn().getResponse().getContentAsString();
        String planId = JsonPath.read(created, "$.id");
        createPlan(anna, "No cover");

        getAs(anna, "/api/v1/plans")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.items[0].coverUrl").doesNotExist())
                .andExpect(jsonPath("$.items[1].id").value(planId))
                .andExpect(jsonPath("$.items[1].coverUrl").isString());
        assertThat(jdbc.queryForObject("SELECT plan_id FROM media_objects WHERE id = ?", UUID.class, cover))
                .hasToString(planId);
    }

    @Test
    void ownerReplacesAndRemovesTheCover() throws Exception {
        TestUser anna = newUser();
        UUID planId = createPlan(anna);
        String url = "/api/v1/plans/" + planId;
        UUID first = upload(anna, "PLAN_COVER");
        UUID second = upload(anna, "PLAN_COVER");

        patchAs(anna, url, "{\"coverMediaId\":\"" + first + "\",\"version\":0}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.coverUrl").isString())
                .andExpect(jsonPath("$.version").value(1));
        patchAs(anna, url, "{\"coverMediaId\":\"" + first + "\",\"version\":1}")   // same cover: no change
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.version").value(1));
        patchAs(anna, url, "{\"title\":\"Renamed\",\"version\":1}")              // absent: cover kept
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.coverUrl").isString());
        patchAs(anna, url, "{\"coverMediaId\":\"" + second + "\",\"version\":2}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.version").value(3));
        assertThat(mediaExists(first)).isFalse();   // replaced cover released (file queued for deletion)
        assertThat(jdbc.queryForObject("SELECT count(*) FROM media_deletions WHERE object_key = ?", Long.class,
                "upload/" + first)).isOne();

        patchAs(anna, url, "{\"coverMediaId\":null,\"version\":3}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.coverUrl").doesNotExist())
                .andExpect(jsonPath("$.version").value(4));
        assertThat(mediaExists(second)).isFalse();
    }

    @Test
    void coverMustBeMyOwnUnusedReadyPlanCoverUpload() throws Exception {
        TestUser anna = newUser();
        TestUser ben = newUser();
        UUID planId = createPlan(anna);
        join(anna, planId, ben);
        String url = "/api/v1/plans/" + planId;

        expectCoverError(patchAs(anna, url, cover(upload(ben, "PLAN_COVER"), 0)), 404, "MEDIA_NOT_FOUND");
        expectCoverError(patchAs(anna, url, cover(upload(anna, "AVATAR"), 0)), 404, "MEDIA_NOT_FOUND");
        expectCoverError(patchAs(anna, url, cover(UUID.randomUUID(), 0)), 404, "MEDIA_NOT_FOUND");
        expectCoverError(patchAs(anna, url, cover(uploadOnly(anna, "PLAN_COVER", PNG), 0)), 422, "MEDIA_NOT_READY");
        UUID used = upload(anna, "PLAN_COVER");
        createWith(anna, "\"coverMediaId\":\"" + used + "\"").andExpect(status().isCreated());
        expectCoverError(patchAs(anna, url, cover(used, 0)), 404, "MEDIA_NOT_FOUND");
        long plansBefore = myPlanCount(anna);
        expectCoverError(createWith(anna, "\"coverMediaId\":\"" + upload(anna, "EVENT_PHOTO") + "\""),
                404, "MEDIA_NOT_FOUND");
        assertThat(myPlanCount(anna)).isEqualTo(plansBefore);   // the refused create left no plan behind

        UUID stale = upload(anna, "PLAN_COVER");
        patchAs(anna, url, "{\"title\":\"Moved on\",\"version\":0}").andExpect(status().isOk());
        expectError(patchAs(anna, url, cover(stale, 0)), 409, "VERSION_CONFLICT");
        assertThat(jdbc.queryForObject("SELECT attached_at IS NULL FROM media_objects WHERE id = ?", Boolean.class,
                stale)).isTrue();
        expectError(patchAs(anna, url, "{\"coverMediaId\":\"not-a-uuid\",\"version\":0}"), 400,
                "VALIDATION_FAILED");

        UUID bens = upload(ben, "PLAN_COVER");
        expectError(patchAs(ben, url, cover(bens, 0)), 403, "FORBIDDEN");
        expectError(patchAs(newUser(), url, cover(bens, 0)), 403, "NOT_PLAN_MEMBER");
        getAs(anna, url).andExpect(jsonPath("$.coverUrl").doesNotExist()).andExpect(jsonPath("$.version").value(1));
        assertThat(jdbc.queryForObject("SELECT attached_at IS NULL FROM media_objects WHERE id = ?", Boolean.class,
                bens)).isTrue();   // a refused PATCH leaves the upload free
    }

    @Test
    void coverShowsInInvitePreviewAndRestoreAndANewOwnerReplacesIt() throws Exception {
        TestUser anna = newUser();
        TestUser ben = newUser();
        String created = createWith(anna, "\"coverMediaId\":\"" + upload(anna, "PLAN_COVER") + "\"")
                .andReturn().getResponse().getContentAsString();
        UUID planId = UUID.fromString(JsonPath.read(created, "$.id"));
        UUID annasCover = jdbc.queryForObject("SELECT cover_media_id FROM plans WHERE id = ?", UUID.class, planId);

        getAs(ben, "/api/v1/invites/" + createInvite(anna, planId, null).joinCode())
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.coverUrl").isString());
        join(anna, planId, ben);

        deletePlan(anna, planId, "Trip").andExpect(status().isOk());
        postAs(anna, "/api/v1/plans/" + planId + "/restore", null)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.coverUrl").isString());

        postAs(anna, "/api/v1/plans/" + planId + "/transfer-ownership", "{\"newOwnerId\":\"" + ben.id() + "\"}")
                .andExpect(status().isNoContent());
        int version = JsonPath.read(getAs(ben, "/api/v1/plans/" + planId).andReturn().getResponse()
                .getContentAsString(), "$.version");
        patchAs(ben, "/api/v1/plans/" + planId, "{\"title\":\"Ben's trip\",\"coverMediaId\":\""
                + upload(ben, "PLAN_COVER") + "\",\"version\":" + version + "}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.coverUrl").isString())
                .andExpect(jsonPath("$.version").value(version + 1));   // title + cover in one request: one bump
        assertThat(mediaExists(annasCover)).isFalse();        // released although uploaded by the previous owner
    }

    @Test
    void plansNeedAToken() throws Exception {
        mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get("/api/v1/plans"))
                .andExpect(status().isUnauthorized());
    }

    // ---------------------------------------------------------------- helpers

    private static String cover(UUID mediaId, long version) {
        return "{\"coverMediaId\":\"" + mediaId + "\",\"version\":" + version + "}";
    }

    private static void expectCoverError(org.springframework.test.web.servlet.ResultActions result, int status,
            String code) throws Exception {
        expectError(result, status, code);
        result.andExpect(jsonPath("$.details.field").value("coverMediaId"));
    }

    private long myPlanCount(TestUser user) {
        return jdbc.queryForObject("SELECT count(*) FROM plan_members WHERE user_id = ?", Long.class, user.id());
    }

    private boolean mediaExists(UUID mediaId) {
        return jdbc.queryForObject("SELECT count(*) FROM media_objects WHERE id = ?", Long.class, mediaId) > 0;
    }

    private org.springframework.test.web.servlet.ResultActions createWith(TestUser user, String override)
            throws Exception {
        String base = "\"title\":\"Trip\",\"startDate\":\"2026-12-12\",\"endDate\":\"2026-12-14\",\"currency\":\"EUR\"";
        String key = override.substring(0, override.indexOf(':'));
        List<String> fields = new java.util.ArrayList<>(List.of(base.split(",(?=\")")));
        fields.removeIf(field -> field.startsWith(key));
        fields.add(override);
        return createPlanRequest(user, "{" + String.join(",", fields) + "}");
    }
}
