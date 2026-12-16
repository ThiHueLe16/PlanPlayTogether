package com.planplaytogether.plan.api.dto;

import com.fasterxml.jackson.annotation.JsonSetter;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Size;
import java.time.LocalDate;
import java.util.Optional;
import java.util.UUID;

/**
 * {@code PATCH /plans/{planId}} body with PATCH semantics: setters run only for properties present in the JSON, so
 * a getter returns {@code null} = absent (unchanged), {@code Optional.empty()} = JSON {@code null} (clear),
 * {@code Optional.of(v)} = set. {@code version} is required (optimistic locking).
 */
public final class UpdatePlanRequest {

    private Optional<@Size(max = 1000) String> title;
    private Optional<@Size(max = 10000) String> description;
    private Optional<@Size(max = 1000) String> destination;
    private Optional<LocalDate> startDate;
    private Optional<LocalDate> endDate;
    private Optional<@Size(max = 10) String> currency;
    private Optional<UUID> coverMediaId;

    @NotNull
    private Long version;

    @JsonSetter("title")
    void setTitle(String value) {
        title = Optional.ofNullable(value);
    }

    @JsonSetter("description")
    void setDescription(String value) {
        description = Optional.ofNullable(value);
    }

    @JsonSetter("destination")
    void setDestination(String value) {
        destination = Optional.ofNullable(value);
    }

    @JsonSetter("startDate")
    void setStartDate(LocalDate value) {
        startDate = Optional.ofNullable(value);
    }

    @JsonSetter("endDate")
    void setEndDate(LocalDate value) {
        endDate = Optional.ofNullable(value);
    }

    @JsonSetter("currency")
    void setCurrency(String value) {
        currency = Optional.ofNullable(value);
    }

    @JsonSetter("coverMediaId")
    void setCoverMediaId(UUID value) {
        coverMediaId = Optional.ofNullable(value);
    }

    @JsonSetter("version")
    void setVersion(Long value) {
        version = value;
    }

    public Optional<String> title() {
        return title;
    }

    public Optional<String> description() {
        return description;
    }

    public Optional<String> destination() {
        return destination;
    }

    public Optional<LocalDate> startDate() {
        return startDate;
    }

    public Optional<LocalDate> endDate() {
        return endDate;
    }

    public Optional<String> currency() {
        return currency;
    }

    public Optional<UUID> coverMediaId() {
        return coverMediaId;
    }

    public Long version() {
        return version;
    }
}
