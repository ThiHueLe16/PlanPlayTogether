package com.planplaytogether.itinerary.api.dto;

import com.fasterxml.jackson.annotation.JsonSetter;
import jakarta.validation.Valid;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.math.BigDecimal;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.Optional;
import java.util.UUID;

/**
 * {@code PATCH /events/{eventId}} with PATCH semantics: setters run only for properties present in the JSON, so a
 * getter returns {@code null} = absent (unchanged), {@code Optional.empty()} = JSON {@code null} (clear),
 * {@code Optional.of(v)} = set. {@code "dayDate": null} moves the event to Ideas; {@code "attendeeIds": null} means
 * everyone is going. {@code version} is required.
 */
public final class UpdateEventRequest {

    private Optional<LocalDate> dayDate;
    private Optional<LocalTime> startTime;
    private Optional<LocalTime> endTime;
    private Optional<@Size(max = 1000) String> title;
    private Optional<@Size(max = 1000) String> placeName;
    private Optional<@Size(max = 3000) String> address;
    private Optional<BigDecimal> lat;
    private Optional<BigDecimal> lng;
    private Optional<@Size(max = 40000) String> notes;
    private Optional<@Size(max = 50) List<@NotNull @Valid EventLinkRequest>> links;
    private Optional<@Size(max = 1000) List<@NotNull UUID>> attendeeIds;

    @NotNull
    private Long version;

    @JsonSetter("dayDate")
    void setDayDate(LocalDate value) {
        dayDate = Optional.ofNullable(value);
    }

    @JsonSetter("startTime")
    void setStartTime(LocalTime value) {
        startTime = Optional.ofNullable(value);
    }

    @JsonSetter("endTime")
    void setEndTime(LocalTime value) {
        endTime = Optional.ofNullable(value);
    }

    @JsonSetter("title")
    void setTitle(String value) {
        title = Optional.ofNullable(value);
    }

    @JsonSetter("placeName")
    void setPlaceName(String value) {
        placeName = Optional.ofNullable(value);
    }

    @JsonSetter("address")
    void setAddress(String value) {
        address = Optional.ofNullable(value);
    }

    @JsonSetter("lat")
    void setLat(BigDecimal value) {
        lat = Optional.ofNullable(value);
    }

    @JsonSetter("lng")
    void setLng(BigDecimal value) {
        lng = Optional.ofNullable(value);
    }

    @JsonSetter("notes")
    void setNotes(String value) {
        notes = Optional.ofNullable(value);
    }

    @JsonSetter("links")
    void setLinks(List<EventLinkRequest> value) {
        links = Optional.ofNullable(value);
    }

    @JsonSetter("attendeeIds")
    void setAttendeeIds(List<UUID> value) {
        attendeeIds = Optional.ofNullable(value);
    }

    @JsonSetter("version")
    void setVersion(Long value) {
        version = value;
    }

    public Optional<LocalDate> dayDate() {
        return dayDate;
    }

    public Optional<LocalTime> startTime() {
        return startTime;
    }

    public Optional<LocalTime> endTime() {
        return endTime;
    }

    public Optional<String> title() {
        return title;
    }

    public Optional<String> placeName() {
        return placeName;
    }

    public Optional<String> address() {
        return address;
    }

    public Optional<BigDecimal> lat() {
        return lat;
    }

    public Optional<BigDecimal> lng() {
        return lng;
    }

    public Optional<String> notes() {
        return notes;
    }

    public Optional<List<EventLinkRequest>> links() {
        return links;
    }

    public Optional<List<UUID>> attendeeIds() {
        return attendeeIds;
    }

    public Long version() {
        return version;
    }
}
