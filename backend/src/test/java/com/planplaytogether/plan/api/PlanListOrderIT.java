package com.planplaytogether.plan.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.contains;
import static org.hamcrest.Matchers.hasSize;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.ApiTestSupport;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;

/** {@code GET /plans?sort=&status=&today=} (contract §6): date order, status filters, paging, and the default. */
class PlanListOrderIT extends ApiTestSupport {

    private static final String TODAY = "2030-06-15";

    private TestUser me;
    /** Plan titles in the order they were created (= joined), oldest first. */
    private final List<String> created = new ArrayList<>();
    /** The two plans with identical dates, in id order (the final tie-break). */
    private List<String> ties;

    @BeforeEach
    void plans() throws Exception {
        me = newUser();
        plan("past-old", "2030-01-01", "2030-01-03");
        plan("past-yesterday", "2030-06-10", "2030-06-14");      // ended the day before today: past
        plan("ongoing", "2030-06-10", "2030-06-20");
        plan("ongoing-today", "2030-06-15", "2030-06-15");       // only today: ongoing, not upcoming
        plan("upcoming-tomorrow", "2030-06-16", "2030-06-18");
        UUID tieA = plan("tie-a", "2030-07-01", "2030-07-02");
        UUID tieB = plan("tie-b", "2030-07-01", "2030-07-02");
        plan("upcoming-later", "2030-09-01", "2030-09-05");
        ties = tieA.toString().compareTo(tieB.toString()) < 0 ? List.of("tie-a", "tie-b") : List.of("tie-b", "tie-a");

        deletePlan(me, createPlan(me, "deleted"), "deleted").andExpect(status().isOk());
        createPlan(newUser(), "someone-elses");
        TestUser friend = newUser();
        UUID left = createPlan(friend, "left");
        join(friend, left, me);
        postAs(me, "/api/v1/plans/" + left + "/leave", null).andExpect(status().isNoContent());
    }

    @Test
    void withoutSortOrStatusTheListIsUnchanged() throws Exception {
        List<String> newestJoinedFirst = new ArrayList<>(created.reversed());

        assertThat(allPages("", 3)).containsExactlyElementsOf(newestJoinedFirst);
        getAs(me, "/api/v1/plans").andExpect(status().isOk())
                .andExpect(jsonPath("$.items", hasSize(8)))
                .andExpect(jsonPath("$.items[0].myNetBalance.amountMinor").value(0))
                .andExpect(jsonPath("$.items[0].unread.chat").exists())
                .andExpect(jsonPath("$.nextCursor").doesNotExist());
    }

    @Test
    void smartPutsOngoingAndUpcomingFirstSoonestFirstThenPastMostRecentFirst() throws Exception {
        List<String> expected = new ArrayList<>(List.of("ongoing", "ongoing-today", "upcoming-tomorrow"));
        expected.addAll(ties);
        expected.addAll(List.of("upcoming-later", "past-yesterday", "past-old"));

        assertThat(titles("sort=SMART&today=" + TODAY)).containsExactlyElementsOf(expected);
        assertThat(titles("status=ALL&today=" + TODAY)).as("status alone sorts the smart way")
                .containsExactlyElementsOf(expected);
    }

    @Test
    void oldestAndNewestFirstGoByStartDate() throws Exception {
        List<String> oldest = new ArrayList<>(List.of("past-old", "past-yesterday", "ongoing", "ongoing-today",
                "upcoming-tomorrow"));
        oldest.addAll(ties);
        oldest.add("upcoming-later");
        List<String> newest = new ArrayList<>(List.of("upcoming-later"));
        newest.addAll(ties);
        newest.addAll(List.of("upcoming-tomorrow", "ongoing-today", "ongoing", "past-yesterday", "past-old"));

        assertThat(titles("sort=OLDEST_FIRST&today=" + TODAY)).containsExactlyElementsOf(oldest);
        assertThat(titles("sort=NEWEST_FIRST&today=" + TODAY)).containsExactlyElementsOf(newest);
    }

    @Test
    void statusFiltersCompareCalendarDaysWithTheCallersToday() throws Exception {
        assertThat(titles("status=ONGOING&today=" + TODAY)).containsExactly("ongoing", "ongoing-today");
        List<String> upcoming = new ArrayList<>(List.of("upcoming-tomorrow"));
        upcoming.addAll(ties);
        upcoming.add("upcoming-later");
        assertThat(titles("status=UPCOMING&today=" + TODAY)).containsExactlyElementsOf(upcoming);
        assertThat(titles("status=PAST&today=" + TODAY)).containsExactly("past-yesterday", "past-old");

        // Combined with a sort.
        assertThat(titles("status=PAST&sort=OLDEST_FIRST&today=" + TODAY)).containsExactly("past-old", "past-yesterday");
        assertThat(titles("status=UPCOMING&sort=NEWEST_FIRST&today=" + TODAY).getFirst()).isEqualTo("upcoming-later");

        // One day later, "ongoing-today" is past and "upcoming-tomorrow" is ongoing.
        assertThat(titles("status=ONGOING&today=2030-06-16")).containsExactly("ongoing", "upcoming-tomorrow");
        assertThat(titles("status=PAST&today=2030-06-16")).containsExactly("ongoing-today", "past-yesterday",
                "past-old");
    }

    @Test
    void anEmptyFilterIsAnEmptyPage() throws Exception {
        getAs(me, "/api/v1/plans?status=ONGOING&today=2031-01-01").andExpect(status().isOk())
                .andExpect(jsonPath("$.items", hasSize(0)))
                .andExpect(jsonPath("$.nextCursor").doesNotExist());
    }

    @Test
    void pagesMeetExactlyAcrossGroupsAndTies() throws Exception {
        for (String order : List.of("sort=SMART", "sort=OLDEST_FIRST", "sort=NEWEST_FIRST", "status=UPCOMING",
                "status=PAST&sort=NEWEST_FIRST")) {
            String query = order + "&today=" + TODAY;
            for (int limit : List.of(1, 2, 3)) {
                assertThat(allPages(query, limit)).as("%s, limit %d", order, limit)
                        .containsExactlyElementsOf(titles(query));
            }
        }
        // The page boundary lands between the two ties and between upcoming and past.
        String first = getAs(me, "/api/v1/plans?sort=SMART&limit=6&today=" + TODAY)
                .andExpect(jsonPath("$.items", hasSize(6))).andReturn().getResponse().getContentAsString();
        getAs(me, "/api/v1/plans?sort=SMART&limit=6&today=" + TODAY + "&cursor=" + nextCursor(first))
                .andExpect(jsonPath("$.items[*].title").value(contains("past-yesterday", "past-old")))
                .andExpect(jsonPath("$.nextCursor").doesNotExist());
    }

    @Test
    void aCursorOnlyContinuesTheOrderThatMadeIt() throws Exception {
        String smart = cursorOf("sort=SMART&limit=2&today=" + TODAY);
        String joined = cursorOf("limit=2");

        expectFieldError(getAs(me, "/api/v1/plans?sort=NEWEST_FIRST&today=" + TODAY + "&cursor=" + smart), "cursor");
        expectFieldError(getAs(me, "/api/v1/plans?sort=SMART&today=2030-06-16&cursor=" + smart), "cursor");
        expectFieldError(getAs(me, "/api/v1/plans?sort=SMART&today=" + TODAY + "&cursor=" + joined), "cursor");
        expectFieldError(getAs(me, "/api/v1/plans?cursor=" + smart), "cursor");
    }

    @Test
    void unknownValuesAreRejectedAndTodayDefaultsToTheServersDay() throws Exception {
        expectError(getAs(me, "/api/v1/plans?sort=ALPHABETICAL"), 400, "VALIDATION_FAILED");
        expectError(getAs(me, "/api/v1/plans?status=UNDATED"), 400, "VALIDATION_FAILED");
        expectError(getAs(me, "/api/v1/plans?sort=SMART&today=15.06.2030"), 400, "VALIDATION_FAILED");
        getAs(me, "/api/v1/plans?sort=SMART").andExpect(status().isOk()).andExpect(jsonPath("$.items", hasSize(8)));
    }

    private UUID plan(String title, String start, String end) throws Exception {
        UUID id = createPlan(me, title);
        jdbc.update("UPDATE plans SET start_date = ?::date, end_date = ?::date WHERE id = ?", start, end, id);
        created.add(title);
        return id;
    }

    private List<String> titles(String query) throws Exception {
        String body = getAs(me, "/api/v1/plans?limit=100&" + query).andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return JsonPath.read(body, "$.items[*].title");
    }

    /** Every page of {@code query}, following {@code nextCursor}; fails on a duplicate. */
    private List<String> allPages(String query, int limit) throws Exception {
        List<String> titles = new ArrayList<>();
        String cursor = null;
        do {
            String url = "/api/v1/plans?limit=" + limit + (query.isEmpty() ? "" : "&" + query)
                    + (cursor == null ? "" : "&cursor=" + cursor);
            String body = getAs(me, url).andExpect(status().isOk()).andReturn().getResponse().getContentAsString();
            List<String> page = JsonPath.read(body, "$.items[*].title");
            assertThat(page).hasSizeLessThanOrEqualTo(limit);
            assertThat(page).noneMatch(titles::contains);
            titles.addAll(page);
            cursor = nextCursor(body);
        } while (cursor != null);
        return titles;
    }

    private String cursorOf(String query) throws Exception {
        String body = getAs(me, "/api/v1/plans?" + query).andReturn().getResponse().getContentAsString();
        return nextCursor(body);
    }

    /** The page's {@code nextCursor}, or {@code null} on the last page (where it is left out). */
    private static String nextCursor(String body) {
        Map<String, Object> page = JsonPath.read(body, "$");
        return (String) page.get("nextCursor");
    }
}
