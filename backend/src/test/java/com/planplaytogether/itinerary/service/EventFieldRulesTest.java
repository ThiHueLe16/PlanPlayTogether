package com.planplaytogether.itinerary.service;

import static com.planplaytogether.common.error.DomainAssertions.assertFieldError;
import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.itinerary.domain.EventContent;
import com.planplaytogether.itinerary.domain.EventLink;
import com.planplaytogether.itinerary.domain.EventSchedule;
import com.planplaytogether.plan.PlanAccess;
import com.planplaytogether.plan.PlanRole;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.Collections;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.Timeout;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;

class EventFieldRulesTest {

    private static final PlanAccess PLAN = new PlanAccess(UUID.randomUUID(), UUID.randomUUID(), "EUR",
            LocalDate.of(2026, 12, 12), LocalDate.of(2026, 12, 14), PlanRole.OWNER);

    @Test
    void contentIsTrimmedAndCoordinatesRoundedToSixDecimals() {
        EventContent content = EventFieldRules.content(" Dinner ", " Hofbräuhaus ", null,
                new BigDecimal("48.13760049"), new BigDecimal("11.5797005"), "  ", null);

        assertThat(content.title()).isEqualTo("Dinner");
        assertThat(content.placeName()).isEqualTo("Hofbräuhaus");
        assertThat(content.notes()).isNull();
        assertThat(content.lat()).isEqualByComparingTo("48.137600");
        assertThat(content.lng()).isEqualByComparingTo("11.579700").hasScaleOf(6);   // HALF_EVEN: ...7005 → ...700
        assertThat(content.links()).isEmpty();
    }

    @Test
    void coordinatesComeInPairsAndWithinRange() {
        assertFieldError(() -> content(new BigDecimal("1"), null), "lng");
        assertFieldError(() -> content(null, new BigDecimal("1")), "lat");
        assertFieldError(() -> content(new BigDecimal("90.000001"), BigDecimal.ZERO), "lat");
        assertThat(content(new BigDecimal("-90"), new BigDecimal("180")).lng()).isEqualByComparingTo("180");
        assertFieldError(() -> content(BigDecimal.ZERO, new BigDecimal("-180.000001")), "lng");
    }

    @Test
    @Timeout(2)
    void hugeExponentsAreRefusedWithoutBuildingTheNumber() {
        assertFieldError(() -> content(new BigDecimal("1e-999999999"), BigDecimal.ZERO), "lat");
        assertFieldError(() -> content(BigDecimal.ZERO, new BigDecimal("1e999999999")), "lng");
        assertFieldError(() -> content(new BigDecimal("-1e999999999"), BigDecimal.ZERO), "lat");
        assertThat(content(new BigDecimal("1e-20"), BigDecimal.ZERO).lat()).isEqualByComparingTo("0");
    }

    @Test
    void linksAreHttpOrHttpsWithAHost() {
        assertThat(links(new EventLink(" Menu ", " https://example.com/a?b=c "))).containsExactly(
                new EventLink("Menu", "https://example.com/a?b=c"));
        assertThat(links(new EventLink(null, "HTTP://EXAMPLE.COM"))).hasSize(1);
    }

    @ParameterizedTest
    @ValueSource(strings = {"ftp://example.com", "javascript:alert(1)", "https://", "example.com", "https://exa mple.com",
            "mailto:a@example.com", "https:///path", "https://bank.example@evil.example/login", "https://user:pw@example.com"})
    void otherLinksAreRefused(String url) {
        assertFieldError(() -> links(new EventLink(null, url)), "links[0].url");
    }

    @Test
    void atMostTenLinksAndNoNullEntries() {
        EventLink ok = new EventLink(null, "https://example.com");
        assertThat(links(Collections.nCopies(10, ok).toArray(EventLink[]::new))).hasSize(10);
        assertFieldError(() -> links(Collections.nCopies(11, ok).toArray(EventLink[]::new)), "links");
        assertFieldError(() -> links(ok, null), "links[1]");
        assertFieldError(() -> links(new EventLink("x".repeat(61), "https://example.com")), "links[0].label");
    }

    @Test
    void timesAreMinutesAndOrdered() {
        EventSchedule schedule = EventFieldRules.schedule(
                new EventSchedule(null, LocalTime.of(9, 0, 59), LocalTime.of(10, 30, 1)), PLAN);
        assertThat(schedule.startTime()).isEqualTo(LocalTime.of(9, 0));
        assertThat(schedule.endTime()).isEqualTo(LocalTime.of(10, 30));

        assertFieldError(() -> EventFieldRules.schedule(new EventSchedule(null, null, LocalTime.NOON), PLAN), "endTime");
        assertFieldError(() -> EventFieldRules.schedule(
                new EventSchedule(null, LocalTime.of(12, 0, 10), LocalTime.of(12, 0, 50)), PLAN), "endTime");
    }

    @Test
    void dayMustBeWithinThePlanInclusive() {
        EventFieldRules.schedule(new EventSchedule(PLAN.startDate(), null, null), PLAN);
        EventFieldRules.schedule(new EventSchedule(PLAN.endDate(), null, null), PLAN);
        assertThatThrownBy(() -> EventFieldRules.schedule(new EventSchedule(PLAN.endDate().plusDays(1), null, null), PLAN))
                .isInstanceOfSatisfying(DomainException.class,
                        ex -> assertThat(ex.code()).isEqualTo(ErrorCode.EVENT_OUTSIDE_PLAN_DATES));
    }

    private static EventContent content(BigDecimal lat, BigDecimal lng) {
        return EventFieldRules.content("Dinner", null, null, lat, lng, null, null);
    }

    private static List<EventLink> links(EventLink... links) {
        return EventFieldRules.content("Dinner", null, null, null, null, null, java.util.Arrays.asList(links)).links();
    }

}
