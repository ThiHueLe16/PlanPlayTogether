package com.planplaytogether.itinerary.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.containsInAnyOrder;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.put;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.ApiTestSupport;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import org.junit.jupiter.api.Test;
import org.springframework.http.MediaType;
import org.springframework.test.web.servlet.ResultActions;

class EventControllerIT extends ApiTestSupport {

    @Test
    void createReturnsTheFullDetail() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, member);

        createEvent(member, planId, """
                {"dayDate":"2026-12-13","startTime":"19:30","endTime":"22:00","title":"  Dinner at Hofbräuhaus ",
                 "placeName":"Hofbräuhaus","address":"Platzl 9\\n80331 München","lat":48.137600,"lng":11.579700,
                 "notes":"Table for 4\\nAsk for the terrace",
                 "links":[{"label":"Menu","url":"https://example.com/menu"},{"url":"http://example.com"}]}
                """)
                .andExpect(status().isCreated())
                .andExpect(jsonPath("$.id").isNotEmpty())
                .andExpect(jsonPath("$.dayDate").value("2026-12-13"))
                .andExpect(jsonPath("$.startTime").value("19:30"))
                .andExpect(jsonPath("$.endTime").value("22:00"))
                .andExpect(jsonPath("$.title").value("Dinner at Hofbräuhaus"))
                .andExpect(jsonPath("$.address").value("Platzl 9\n80331 München"))
                .andExpect(jsonPath("$.lat").value(48.1376))
                .andExpect(jsonPath("$.lng").value(11.5797))
                .andExpect(jsonPath("$.linkCount").value(2))
                .andExpect(jsonPath("$.links[0].label").value("Menu"))
                .andExpect(jsonPath("$.links[1].label").doesNotExist())
                .andExpect(jsonPath("$.links[1].url").value("http://example.com"))
                .andExpect(jsonPath("$.photoCount").value(0))
                .andExpect(jsonPath("$.everyoneGoing").value(true))
                .andExpect(jsonPath("$.attendeeCount").value(2))
                .andExpect(jsonPath("$.attendees", hasSize(0)))
                .andExpect(jsonPath("$.createdBy.id").value(member.id().toString()))
                .andExpect(jsonPath("$.version").value(0))
                .andExpect(jsonPath("$.expenseTotal").doesNotExist());
    }

    @Test
    void createValidatesFields() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);

        expectFieldError(createEvent(owner, planId, "{}"), "title");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"  \"}"), "title");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"" + "x".repeat(121) + "\"}"), "title");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"A\",\"endTime\":\"10:00\"}"), "endTime");
        expectFieldError(createEvent(owner, planId,
                "{\"title\":\"A\",\"startTime\":\"10:00\",\"endTime\":\"10:00\"}"), "endTime");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"A\",\"lat\":48.1}"), "lng");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"A\",\"lat\":91,\"lng\":0}"), "lat");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"A\",\"lat\":0,\"lng\":-180.5}"), "lng");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"A\",\"placeName\":\"a\\nb\"}"), "placeName");
        expectFieldError(createEvent(owner, planId,
                "{\"title\":\"A\",\"links\":[{\"url\":\"ftp://example.com\"}]}"), "links[0].url");
        expectFieldError(createEvent(owner, planId,
                "{\"title\":\"A\",\"links\":[{\"url\":\"https://ok.example\"},{\"url\":\"javascript:alert(1)\"}]}"),
                "links[1].url");
        expectFieldError(createEvent(owner, planId, "{\"title\":\"A\",\"links\":[{\"url\":\"not a url\"}]}"),
                "links[0].url");
        expectFieldError(createEvent(owner, planId,
                "{\"title\":\"A\",\"links\":[" + "{\"url\":\"https://a.example\"},".repeat(10)
                        + "{\"url\":\"https://a.example\"}]}"), "links");
    }

    @Test
    void linksAreStoredAsAJsonArrayOfLabelAndUrl() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = eventId(createEvent(owner, planId,
                "{\"title\":\"A\",\"links\":[{\"label\":\"Menu\",\"url\":\"https://example.com/m\"}]}"));

        String stored = jdbc.queryForObject("SELECT links::text FROM itinerary_events WHERE id = ?", String.class, eventId);
        assertThat(stored).isEqualTo("[{\"url\": \"https://example.com/m\", \"label\": \"Menu\"}]");
    }

    @Test
    void dayMustBeWithinThePlan() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);   // 2026-12-12 .. 2026-12-14

        createEvent(owner, planId, "{\"title\":\"Early\",\"dayDate\":\"2026-12-11\"}")
                .andExpect(status().isUnprocessableContent())
                .andExpect(jsonPath("$.code").value("EVENT_OUTSIDE_PLAN_DATES"))
                .andExpect(jsonPath("$.details.startDate").value("2026-12-12"))
                .andExpect(jsonPath("$.details.endDate").value("2026-12-14"));
        createEvent(owner, planId, "{\"title\":\"Last day\",\"dayDate\":\"2026-12-14\"}").andExpect(status().isCreated());
    }

    @Test
    void itineraryHasEveryDaySortedAndTheIdeas() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        createEvent(owner, planId, "{\"title\":\"Untimed\",\"dayDate\":\"2026-12-12\"}");
        createEvent(owner, planId, "{\"title\":\"Late\",\"dayDate\":\"2026-12-12\",\"startTime\":\"21:00\"}");
        createEvent(owner, planId, "{\"title\":\"Early\",\"dayDate\":\"2026-12-12\",\"startTime\":\"08:15\"}");
        createEvent(owner, planId, "{\"title\":\"Last day\",\"dayDate\":\"2026-12-14\"}");
        createEvent(owner, planId, "{\"title\":\"Maybe a museum\"}");

        getAs(owner, "/api/v1/plans/" + planId + "/itinerary")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.days[*].date").value(contains("2026-12-12", "2026-12-13", "2026-12-14")))
                .andExpect(jsonPath("$.days[0].events[*].title").value(contains("Early", "Late", "Untimed")))
                .andExpect(jsonPath("$.days[1].events", hasSize(0)))
                .andExpect(jsonPath("$.days[2].events[0].title").value("Last day"))
                .andExpect(jsonPath("$.ideas[*].title").value(contains("Maybe a museum")))
                .andExpect(jsonPath("$.ideas[0].dayDate").doesNotExist());
    }

    @Test
    void patchMovesEditsAndClears() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = eventId(createEvent(owner, planId, """
                {"title":"Dinner","dayDate":"2026-12-12","startTime":"19:00","placeName":"Hofbräuhaus",
                 "links":[{"url":"https://example.com"}]}"""));

        patchAs(owner, "/api/v1/events/" + eventId,
                "{\"dayDate\":null,\"placeName\":null,\"links\":null,\"title\":\"Dinner?\",\"version\":0}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.dayDate").doesNotExist())
                .andExpect(jsonPath("$.startTime").value("19:00"))
                .andExpect(jsonPath("$.placeName").doesNotExist())
                .andExpect(jsonPath("$.links", hasSize(0)))
                .andExpect(jsonPath("$.title").value("Dinner?"))
                .andExpect(jsonPath("$.version").value(1));
        getAs(owner, "/api/v1/plans/" + planId + "/itinerary").andExpect(jsonPath("$.ideas[0].id").value(eventId.toString()));

        patchAs(owner, "/api/v1/events/" + eventId, "{\"title\":\"Dinner?\",\"version\":1}")
                .andExpect(jsonPath("$.version").value(1));   // nothing changed
        expectFieldError(patchAs(owner, "/api/v1/events/" + eventId, "{\"title\":null,\"version\":1}"), "title");
        expectFieldError(patchAs(owner, "/api/v1/events/" + eventId, "{\"title\":\"x\"}"), "version");
        expectFieldError(patchAs(owner, "/api/v1/events/" + eventId, "{\"endTime\":\"18:00\",\"version\":1}"),
                "endTime");
        expectError(patchAs(owner, "/api/v1/events/" + eventId, "{\"dayDate\":\"2027-01-01\",\"version\":1}"), 422,
                "EVENT_OUTSIDE_PLAN_DATES");
        patchAs(owner, "/api/v1/events/" + eventId, "{\"title\":\"Stale\",\"version\":0}")
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("VERSION_CONFLICT"))
                .andExpect(jsonPath("$.details.currentVersion").value(1));
    }

    @Test
    void anyMemberMayEditButOnlyCreatorOrOwnerMayDelete() throws Exception {
        TestUser owner = newUser();
        TestUser creator = newUser();
        TestUser other = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, creator);
        join(owner, planId, other);
        UUID first = eventId(createEvent(creator, planId, "{\"title\":\"Hike\"}"));
        UUID second = eventId(createEvent(creator, planId, "{\"title\":\"Spa\"}"));

        patchAs(other, "/api/v1/events/" + first, "{\"title\":\"Long hike\",\"version\":0}").andExpect(status().isOk());
        expectError(deleteAs(other, "/api/v1/events/" + first), 403, "FORBIDDEN");

        deleteAs(creator, "/api/v1/events/" + first)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.movedExpenseCount").value(0))
                .andExpect(jsonPath("$.deletedExpenseCount").value(0))
                .andExpect(jsonPath("$.deletedPhotoCount").value(0));
        deleteAs(owner, "/api/v1/events/" + second + "?deleteExpenses=true").andExpect(status().isOk());

        expectError(getAs(owner, "/api/v1/events/" + first), 404, "EVENT_NOT_FOUND");
        expectError(deleteAs(owner, "/api/v1/events/" + first), 404, "EVENT_NOT_FOUND");
        expectError(patchAs(owner, "/api/v1/events/" + first, "{\"title\":\"x\",\"version\":1}"), 404,
                "EVENT_NOT_FOUND");
        getAs(owner, "/api/v1/plans/" + planId + "/itinerary").andExpect(jsonPath("$.ideas", hasSize(0)));
        assertThat(jdbc.queryForObject("SELECT deleted_at IS NOT NULL FROM itinerary_events WHERE id = ?",
                Boolean.class, first)).isTrue();
    }

    @Test
    void deletingAnEventRemovesItsPhotos() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = eventId(createEvent(owner, planId, "{\"title\":\"Hike\"}"));
        UUID media = UUID.randomUUID();
        jdbc.update("INSERT INTO media_objects (id, owner_id, plan_id, kind, object_key, content_type, size_bytes, status) "
                + "VALUES (?, ?, ?, 'EVENT_PHOTO', ?, 'image/jpeg', 10, 'READY')", media, owner.id(), planId, "k/" + media);
        jdbc.update("INSERT INTO event_photos (id, event_id, media_id, uploaded_by) VALUES (?, ?, ?, ?)",
                UUID.randomUUID(), eventId, media, owner.id());
        getAs(owner, "/api/v1/events/" + eventId).andExpect(jsonPath("$.photoCount").value(1));
        getAs(owner, "/api/v1/plans/" + planId + "/deletion-preview")
                .andExpect(jsonPath("$.eventCount").value(1))
                .andExpect(jsonPath("$.photoCount").value(1));

        deleteAs(owner, "/api/v1/events/" + eventId).andExpect(jsonPath("$.deletedPhotoCount").value(1));

        assertThat(jdbc.queryForObject("SELECT count(*) FROM event_photos WHERE event_id = ?", Long.class, eventId))
                .isZero();
        getAs(owner, "/api/v1/plans/" + planId + "/deletion-preview")
                .andExpect(jsonPath("$.eventCount").value(0))
                .andExpect(jsonPath("$.photoCount").value(0));
    }

    @Test
    void attendeesCanBeListedResetAndNobody() throws Exception {
        TestUser owner = newUser();
        TestUser anna = newUser();
        TestUser ben = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, anna);
        join(owner, planId, ben);
        UUID eventId = eventId(createEvent(owner, planId,
                "{\"title\":\"Dinner\",\"attendeeIds\":[\"" + anna.id() + "\",\"" + ben.id() + "\",\"" + anna.id() + "\"]}"));
        String url = "/api/v1/events/" + eventId + "/attendees";

        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendeeCount").value(2))
                .andExpect(jsonPath("$.attendees[*].id").value(containsInAnyOrder(anna.id().toString(), ben.id().toString())));

        putAs(owner, url, "{\"userIds\":[]}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendeeCount").value(0));
        putAs(owner, url, "{\"everyone\":true}")
                .andExpect(jsonPath("$.everyoneGoing").value(true))
                .andExpect(jsonPath("$.attendeeCount").value(3))
                .andExpect(jsonPath("$.attendees", hasSize(0)))
                .andExpect(jsonPath("$.version").value(0));   // attendance never bumps the version

        expectFieldError(putAs(owner, url, "{}"), "userIds");
        expectFieldError(putAs(owner, url, "{\"everyone\":true,\"userIds\":[]}"), "userIds");
        expectFieldError(putAs(owner, url, "{\"everyone\":false}"), "userIds");
        putAs(owner, url, "{\"userIds\":[\"" + newUser().id() + "\"]}")
                .andExpect(status().isUnprocessableContent())
                .andExpect(jsonPath("$.code").value("PARTICIPANT_NOT_MEMBER"))
                .andExpect(jsonPath("$.details.userIds", hasSize(1)));
    }

    @Test
    void goingAndNotGoingKeepEveryoneAndNobodyApart() throws Exception {
        TestUser owner = newUser();
        TestUser anna = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, anna);
        UUID eventId = eventId(createEvent(owner, planId, "{\"title\":\"Dinner\"}"));
        String me = "/api/v1/events/" + eventId + "/attendees/me";

        postAs(anna, me, null).andExpect(status().isNoContent());   // everyone is going already
        getAs(anna, "/api/v1/events/" + eventId).andExpect(jsonPath("$.everyoneGoing").value(true));

        deleteAs(anna, me).andExpect(status().isNoContent());       // everyone but Anna
        getAs(anna, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendees[*].id").value(contains(owner.id().toString())));

        deleteAs(owner, me).andExpect(status().isNoContent());      // the last one out: nobody, not everyone
        getAs(anna, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendeeCount").value(0));

        postAs(anna, me, null).andExpect(status().isNoContent());
        postAs(anna, me, null).andExpect(status().isNoContent());   // twice is fine
        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.attendees[*].id").value(contains(anna.id().toString())))
                .andExpect(jsonPath("$.version").value(0));
    }

    @Test
    void concurrentNotGoingFromEveryoneLosesNobody() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        List<TestUser> members = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            TestUser member = newUser();
            join(owner, planId, member);
            members.add(member);
        }
        UUID eventId = eventId(createEvent(owner, planId, "{\"title\":\"Dinner\"}"));
        List<Callable<Integer>> calls = new ArrayList<>();
        for (TestUser member : members) {
            calls.add(() -> deleteAs(member, "/api/v1/events/" + eventId + "/attendees/me")
                    .andReturn().getResponse().getStatus());
        }

        assertThat(inParallel(calls)).containsOnly(204);

        // Each "not going" ran on the list the previous one left: only the owner is still going.
        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendees[*].id").value(contains(owner.id().toString())));
    }

    @Test
    void attendanceRacingAPatchDoesNotConflictWithIt() throws Exception {
        TestUser owner = newUser();
        TestUser anna = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, anna);
        UUID eventId = eventId(createEvent(owner, planId, "{\"title\":\"Dinner\"}"));

        List<Integer> statuses = inParallel(List.<Callable<Integer>>of(
                () -> patchAs(owner, "/api/v1/events/" + eventId, "{\"title\":\"Late dinner\",\"version\":0}")
                        .andReturn().getResponse().getStatus(),
                () -> deleteAs(anna, "/api/v1/events/" + eventId + "/attendees/me").andReturn().getResponse().getStatus()));

        assertThat(statuses).containsExactly(200, 204);
        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.title").value("Late dinner"))
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendees[*].id").value(contains(owner.id().toString())))
                .andExpect(jsonPath("$.version").value(1));
    }

    @Test
    void patchCanSetAndResetAttendees() throws Exception {
        TestUser owner = newUser();
        TestUser anna = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, anna);
        UUID eventId = eventId(createEvent(owner, planId, "{\"title\":\"Dinner\"}"));

        patchAs(owner, "/api/v1/events/" + eventId, "{\"attendeeIds\":[\"" + anna.id() + "\"],\"version\":0}")
                .andExpect(jsonPath("$.everyoneGoing").value(false))
                .andExpect(jsonPath("$.attendeeCount").value(1));
        patchAs(owner, "/api/v1/events/" + eventId, "{\"attendeeIds\":null,\"version\":0}")
                .andExpect(jsonPath("$.everyoneGoing").value(true))
                .andExpect(jsonPath("$.attendeeCount").value(2));
    }

    @Test
    void attendeesWhoLeftAreShownAsFormerAndNotCounted() throws Exception {
        TestUser owner = newUser();
        TestUser anna = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, anna);
        UUID eventId = eventId(createEvent(anna, planId,
                "{\"title\":\"Dinner\",\"attendeeIds\":[\"" + owner.id() + "\",\"" + anna.id() + "\"]}"));
        postAs(anna, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());

        getAs(owner, "/api/v1/events/" + eventId)
                .andExpect(jsonPath("$.attendeeCount").value(1))
                .andExpect(jsonPath("$.attendees", hasSize(2)))
                .andExpect(jsonPath("$.attendees[?(@.id == '%s')].isFormerMember", anna.id()).value(true))
                .andExpect(jsonPath("$.createdBy.isFormerMember").value(true));
        expectError(postAs(anna, "/api/v1/events/" + eventId + "/attendees/me", null), 403, "NOT_PLAN_MEMBER");
    }

    @Test
    void planDatesCannotStrandEvents() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        UUID lastDay = eventId(createEvent(owner, planId, "{\"title\":\"Brunch\",\"dayDate\":\"2026-12-14\"}"));
        createEvent(owner, planId, "{\"title\":\"Idea\"}");

        patchAs(owner, "/api/v1/plans/" + planId, "{\"endDate\":\"2026-12-13\",\"version\":0}")
                .andExpect(status().isUnprocessableContent())
                .andExpect(jsonPath("$.code").value("EVENT_OUTSIDE_PLAN_DATES"))
                .andExpect(jsonPath("$.details.eventIds").value(contains(lastDay.toString())));

        patchAs(owner, "/api/v1/events/" + lastDay, "{\"dayDate\":null,\"version\":0}").andExpect(status().isOk());
        patchAs(owner, "/api/v1/plans/" + planId, "{\"endDate\":\"2026-12-13\",\"version\":0}")
                .andExpect(status().isOk());
    }

    @Test
    void everyEndpointIsForActiveMembersOnly() throws Exception {
        TestUser owner = newUser();
        TestUser stranger = newUser();
        UUID planId = createPlan(owner);
        UUID eventId = eventId(createEvent(owner, planId, "{\"title\":\"Dinner\"}"));
        String event = "/api/v1/events/" + eventId;

        expectError(getAs(stranger, "/api/v1/plans/" + planId + "/itinerary"), 403, "NOT_PLAN_MEMBER");
        expectError(createEvent(stranger, planId, "{\"title\":\"x\"}"), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(stranger, event), 403, "NOT_PLAN_MEMBER");
        expectError(patchAs(stranger, event, "{\"title\":\"x\",\"version\":0}"), 403, "NOT_PLAN_MEMBER");
        expectError(putAs(stranger, event + "/attendees", "{\"everyone\":true}"), 403, "NOT_PLAN_MEMBER");
        expectError(postAs(stranger, event + "/attendees/me", null), 403, "NOT_PLAN_MEMBER");
        expectError(deleteAs(stranger, event + "/attendees/me"), 403, "NOT_PLAN_MEMBER");
        expectError(deleteAs(stranger, event), 403, "NOT_PLAN_MEMBER");
        expectError(getAs(owner, "/api/v1/events/" + UUID.randomUUID()), 404, "EVENT_NOT_FOUND");

        deletePlan(owner, planId, "Munich Weekend").andExpect(status().isOk());
        expectError(getAs(owner, "/api/v1/plans/" + planId + "/itinerary"), 404, "PLAN_NOT_FOUND");
        expectError(getAs(owner, event), 404, "PLAN_NOT_FOUND");
    }

    private ResultActions createEvent(TestUser user, UUID planId, String json) throws Exception {
        return postAs(user, "/api/v1/plans/" + planId + "/events", json);
    }

    private ResultActions putAs(TestUser user, String url, String json) throws Exception {
        return mvc.perform(put(url).header("Authorization", "Bearer " + user.token())
                .contentType(MediaType.APPLICATION_JSON).content(json));
    }

    private static UUID eventId(ResultActions created) throws Exception {
        String body = created.andExpect(status().isCreated()).andReturn().getResponse().getContentAsString();
        return UUID.fromString(JsonPath.read(body, "$.id"));
    }
}
