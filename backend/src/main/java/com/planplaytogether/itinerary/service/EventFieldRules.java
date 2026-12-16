package com.planplaytogether.itinerary.service;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.validation.TextInput;
import com.planplaytogether.itinerary.domain.EventContent;
import com.planplaytogether.itinerary.domain.EventLink;
import com.planplaytogether.itinerary.domain.EventSchedule;
import com.planplaytogether.plan.PlanAccess;
import java.math.BigDecimal;
import java.math.RoundingMode;
import java.net.URI;
import java.net.URISyntaxException;
import java.time.LocalTime;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.List;
import java.util.Locale;
import java.util.Map;

/**
 * Event field rules (contract §7), mirroring the schema's lengths and CHECKs so users get {@code 400 VALIDATION_FAILED}
 * (or {@code 422 EVENT_OUTSIDE_PLAN_DATES}) instead of a database error.
 */
final class EventFieldRules {

    static final int TITLE_MAX = 120;
    static final int PLACE_NAME_MAX = 120;
    static final int ADDRESS_MAX = 300;
    static final int NOTES_MAX = 4000;
    static final int LINKS_MAX = 10;
    static final int LINK_LABEL_MAX = 60;
    static final int LINK_URL_MAX = 2048;
    private static final int COORDINATE_SCALE = 6;
    private static final int MAX_INPUT_SCALE = 20;

    private EventFieldRules() {
    }

    static EventContent content(String title, String placeName, String address, BigDecimal lat, BigDecimal lng,
            String notes, List<EventLink> links) {
        if ((lat == null) != (lng == null)) {
            throw DomainException.invalidField(lat == null ? "lat" : "lng", "lat and lng must be sent together");
        }
        return new EventContent(
                TextInput.requiredLine(title, "title", TITLE_MAX),
                TextInput.optional(placeName, "placeName", PLACE_NAME_MAX, false),
                TextInput.optional(address, "address", ADDRESS_MAX, true),
                coordinate(lat, "lat", 90),
                coordinate(lng, "lng", 180),
                TextInput.optional(notes, "notes", NOTES_MAX, true),
                links(links));
    }

    /** Both times optional (minutes); {@code endTime} needs a {@code startTime} and must be after it; the day within the plan. */
    static EventSchedule schedule(EventSchedule raw, PlanAccess plan) {
        EventSchedule schedule = new EventSchedule(raw.dayDate(), minutes(raw.startTime()), minutes(raw.endTime()));
        if (schedule.endTime() != null) {
            if (schedule.startTime() == null) {
                throw DomainException.invalidField("endTime", "needs a startTime");
            }
            if (!schedule.endTime().isAfter(schedule.startTime())) {
                throw DomainException.invalidField("endTime", "must be after startTime");
            }
        }
        if (schedule.dayDate() != null
                && (schedule.dayDate().isBefore(plan.startDate()) || schedule.dayDate().isAfter(plan.endDate()))) {
            throw new DomainException(ErrorCode.EVENT_OUTSIDE_PLAN_DATES,
                    "The day must be within the plan's dates. Put it in Ideas instead?",
                    Map.of("startDate", plan.startDate().toString(), "endDate", plan.endDate().toString()));
        }
        return schedule;
    }

    /** Times are minutes ("12:00", contract §1): seconds are dropped. */
    private static LocalTime minutes(LocalTime time) {
        return time == null ? null : time.truncatedTo(ChronoUnit.MINUTES);
    }

    private static BigDecimal coordinate(BigDecimal value, String field, int max) {
        if (value == null) {
            return null;
        }
        // Range and scale BEFORE rounding: JSON allows "1e-999999999", and setScale on that would build a number with a
        // billion digits (a one-request denial of service). compareTo is cheap for such values.
        if (value.abs().compareTo(BigDecimal.valueOf(max)) > 0) {
            throw DomainException.invalidField(field, "must be between -" + max + " and " + max);
        }
        if (value.scale() > MAX_INPUT_SCALE) {
            throw DomainException.invalidField(field, "has too many decimals");
        }
        return value.setScale(COORDINATE_SCALE, RoundingMode.HALF_EVEN);
    }

    private static List<EventLink> links(List<EventLink> raw) {
        if (raw == null) {
            return List.of();
        }
        if (raw.size() > LINKS_MAX) {
            throw DomainException.invalidField("links", "at most " + LINKS_MAX + " links");
        }
        List<EventLink> links = new ArrayList<>();
        for (int i = 0; i < raw.size(); i++) {
            EventLink link = raw.get(i);
            String prefix = "links[" + i + "].";
            if (link == null) {
                throw DomainException.invalidField("links[" + i + "]", "must not be null");
            }
            String label = TextInput.optional(link.label(), prefix + "label", LINK_LABEL_MAX, false);
            links.add(new EventLink(label, url(link.url(), prefix + "url")));
        }
        return links;
    }

    /** Absolute http(s) URL with a host and no userinfo, no spaces/control characters, at most 2048 characters. */
    private static String url(String raw, String field) {
        String text = TextInput.requiredLine(raw, field, LINK_URL_MAX);
        try {
            URI uri = new URI(text);
            String scheme = uri.getScheme() == null ? "" : uri.getScheme().toLowerCase(Locale.ROOT);
            // userinfo ("https://bank.example@evil.example") makes a link look like another site: refused
            if (!(scheme.equals("http") || scheme.equals("https")) || uri.getHost() == null || uri.getRawUserInfo() != null) {
                throw DomainException.invalidField(field, "must be an http or https link");
            }
            return text;
        } catch (URISyntaxException ex) {
            throw DomainException.invalidField(field, "must be an http or https link");
        }
    }
}
