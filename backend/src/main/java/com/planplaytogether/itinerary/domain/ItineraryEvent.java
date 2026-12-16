package com.planplaytogether.itinerary.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.LocalDate;
import java.time.LocalTime;
import java.util.List;
import java.util.UUID;
import org.hibernate.annotations.DynamicUpdate;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.annotations.OptimisticLock;
import org.hibernate.annotations.UuidGenerator;
import org.hibernate.type.SqlTypes;

/**
 * An itinerary event (table {@code itinerary_events}). {@code dayDate == null} = the Ideas bucket. Soft-deleted via
 * {@code deleted_at}; {@code @Version} for PATCH ({@code 409 VERSION_CONFLICT}). Attendee rows live in
 * {@code event_attendees}; {@link #isEveryoneAttends()} says whether they count at all.
 */
@Entity
@DynamicUpdate
@Table(name = "itinerary_events")
public class ItineraryEvent {

    @Id
    @GeneratedValue
    @UuidGenerator(style = UuidGenerator.Style.VERSION_7)
    private UUID id;

    @Column(name = "plan_id", nullable = false, updatable = false)
    private UUID planId;

    @Column(name = "day_date")
    private LocalDate dayDate;

    @Column(name = "start_time")
    private LocalTime startTime;

    @Column(name = "end_time")
    private LocalTime endTime;

    @Column(nullable = false, length = 120)
    private String title;

    @Column(name = "place_name", length = 120)
    private String placeName;

    @Column(length = 300)
    private String address;

    @Column(precision = 9, scale = 6)
    private BigDecimal lat;

    @Column(precision = 9, scale = 6)
    private BigDecimal lng;

    @Column(length = 4000)
    private String notes;

    @JdbcTypeCode(SqlTypes.JSON)
    @Column(nullable = false)
    private List<EventLink> links;

    /** Attendance is changed by many people: never bumps {@code version} (no conflict with a concurrent PATCH). */
    @OptimisticLock(excluded = true)
    @Column(name = "everyone_attends", nullable = false)
    private boolean everyoneAttends;

    @Column(name = "created_by", nullable = false, updatable = false)
    private UUID createdBy;

    @Version
    private long version;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @OptimisticLock(excluded = true)
    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Column(name = "deleted_at")
    private Instant deletedAt;

    protected ItineraryEvent() {
    }

    public ItineraryEvent(UUID planId, EventSchedule schedule, EventContent content, boolean everyoneAttends,
            UUID createdBy, Instant now) {
        this.planId = planId;
        this.createdBy = createdBy;
        this.createdAt = now;
        this.everyoneAttends = everyoneAttends;
        assign(schedule, content, now);
    }

    /** Replaces every editable field (the service merges a PATCH into the current values first). */
    public void apply(EventSchedule schedule, EventContent content, Instant now) {
        assign(schedule, content, now);
    }

    private void assign(EventSchedule schedule, EventContent content, Instant now) {
        this.dayDate = schedule.dayDate();
        this.startTime = schedule.startTime();
        this.endTime = schedule.endTime();
        this.title = content.title();
        this.placeName = content.placeName();
        this.address = content.address();
        this.lat = content.lat();
        this.lng = content.lng();
        this.notes = content.notes();
        this.links = List.copyOf(content.links());
        this.updatedAt = now;
    }

    public void setEveryoneAttends(boolean everyoneAttends, Instant now) {
        this.everyoneAttends = everyoneAttends;
        this.updatedAt = now;
    }

    public void softDelete(Instant now) {
        this.deletedAt = now;
        this.updatedAt = now;
    }

    public EventSchedule schedule() {
        return new EventSchedule(dayDate, startTime, endTime);
    }

    public EventContent content() {
        return new EventContent(title, placeName, address, lat, lng, notes, List.copyOf(links));
    }

    public boolean isDeleted() {
        return deletedAt != null;
    }

    public UUID getId() {
        return id;
    }

    public UUID getPlanId() {
        return planId;
    }

    public boolean isEveryoneAttends() {
        return everyoneAttends;
    }

    public UUID getCreatedBy() {
        return createdBy;
    }

    public long getVersion() {
        return version;
    }
}
