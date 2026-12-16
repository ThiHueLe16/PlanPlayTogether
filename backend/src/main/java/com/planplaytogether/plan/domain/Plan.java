package com.planplaytogether.plan.domain;

import org.hibernate.annotations.DynamicUpdate;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import java.time.Duration;
import java.time.Instant;
import java.time.LocalDate;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.annotations.UuidGenerator;
import org.hibernate.type.SqlTypes;

/**
 * A plan (table {@code plans}). Write model only; reads use projections. {@code @Version} → {@code 409
 * VERSION_CONFLICT}. The currency can only change while no expense or settlement references it: the composite FKs
 * {@code expenses_plan_currency_fk} / {@code settlements_plan_currency_fk} reject the UPDATE otherwise.
 * Soft delete sets {@code deleted_at}, {@code deleted_by} and {@code purge_after} together (CHECK
 * {@code plans_deletion_state}).
 */
@Entity
@DynamicUpdate
@Table(name = "plans")
public class Plan {

    @Id
    @GeneratedValue
    @UuidGenerator(style = UuidGenerator.Style.VERSION_7)
    private UUID id;

    @Column(nullable = false, length = 100)
    private String title;

    @Column(length = 2000)
    private String description;

    @Column(length = 120)
    private String destination;

    @Column(name = "start_date", nullable = false)
    private LocalDate startDate;

    @Column(name = "end_date", nullable = false)
    private LocalDate endDate;

    @JdbcTypeCode(SqlTypes.CHAR)
    @Column(nullable = false, length = 3)
    private String currency;

    @Column(name = "cover_media_id")
    private UUID coverMediaId;

    @Column(name = "created_by", nullable = false, updatable = false)
    private UUID createdBy;

    @Version
    @Column(nullable = false)
    private long version;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Column(name = "deleted_at")
    private Instant deletedAt;

    @Column(name = "deleted_by")
    private UUID deletedBy;

    @Column(name = "purge_after")
    private Instant purgeAfter;

    protected Plan() {
        // for JPA
    }

    public Plan(String title, String description, String destination, LocalDate startDate, LocalDate endDate,
            String currency, UUID createdBy, Instant now) {
        this.title = title;
        this.description = description;
        this.destination = destination;
        this.startDate = startDate;
        this.endDate = endDate;
        this.currency = currency;
        this.createdBy = createdBy;
        this.createdAt = now;
        this.updatedAt = now;
    }

    public void changeTitle(String title, Instant now) {
        this.title = title;
        this.updatedAt = now;
    }

    public void changeDescription(String description, Instant now) {
        this.description = description;
        this.updatedAt = now;
    }

    public void changeDestination(String destination, Instant now) {
        this.destination = destination;
        this.updatedAt = now;
    }

    public void reschedule(LocalDate startDate, LocalDate endDate, Instant now) {
        this.startDate = startDate;
        this.endDate = endDate;
        this.updatedAt = now;
    }

    public void changeCurrency(String currency, Instant now) {
        this.currency = currency;
        this.updatedAt = now;
    }

    /** {@code null} removes the cover. The caller attaches the new media and releases the old one. */
    public void changeCover(UUID coverMediaId, Instant now) {
        this.coverMediaId = coverMediaId;
        this.updatedAt = now;
    }

    /** Times in microseconds, like {@code timestamptz}, so what the API answers equals what is read back later. */
    public void softDelete(UUID deletedBy, Instant now, Duration restoreWindow) {
        Instant at = now.truncatedTo(ChronoUnit.MICROS);
        this.deletedAt = at;
        this.deletedBy = deletedBy;
        this.purgeAfter = at.plus(restoreWindow);
        this.updatedAt = at;
    }

    /** Back from the restore window: clears the deletion columns together (CHECK {@code plans_deletion_state}). */
    public void restore(Instant now) {
        this.deletedAt = null;
        this.deletedBy = null;
        this.purgeAfter = null;
        this.updatedAt = now;
    }

    public boolean isDeleted() {
        return deletedAt != null;
    }

    public UUID getId() {
        return id;
    }

    public String getTitle() {
        return title;
    }

    public String getDescription() {
        return description;
    }

    public String getDestination() {
        return destination;
    }

    public LocalDate getStartDate() {
        return startDate;
    }

    public LocalDate getEndDate() {
        return endDate;
    }

    public String getCurrency() {
        return currency;
    }

    public long getVersion() {
        return version;
    }

    public Instant getDeletedAt() {
        return deletedAt;
    }

    public UUID getCoverMediaId() {
        return coverMediaId;
    }

    public UUID getDeletedBy() {
        return deletedBy;
    }

    public Instant getPurgeAfter() {
        return purgeAfter;
    }
}
