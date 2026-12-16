package com.planplaytogether.expense.domain;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.hibernate.annotations.DynamicUpdate;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.annotations.UuidGenerator;
import org.hibernate.type.SqlTypes;

/**
 * "I paid you back" (table {@code settlements}): the debtor ({@code fromUser}) claims a payment to the creditor
 * ({@code toUser}) with a proof screenshot; only a CONFIRMED settlement reduces their pairwise balance. Transitions
 * are decided by {@link SettlementStateMachine}; the schema allows one PENDING settlement per pair.
 */
@Entity
@DynamicUpdate
@Table(name = "settlements")
public class Settlement {

    @Id
    @GeneratedValue
    @UuidGenerator(style = UuidGenerator.Style.VERSION_7)
    private UUID id;

    @Column(name = "plan_id", nullable = false, updatable = false)
    private UUID planId;

    @Column(name = "from_user", nullable = false, updatable = false)
    private UUID fromUser;

    @Column(name = "to_user", nullable = false, updatable = false)
    private UUID toUser;

    @Column(name = "amount_minor", nullable = false, updatable = false)
    private long amountMinor;

    @JdbcTypeCode(SqlTypes.CHAR)
    @Column(nullable = false, length = 3, updatable = false)
    private String currency;

    @Column(name = "proof_media_id", nullable = false, updatable = false)
    private UUID proofMediaId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 25)
    private SettlementStatus status;

    @Column(length = 500, updatable = false)
    private String note;

    @Column(name = "reject_reason", length = 500)
    private String rejectReason;

    @Version
    private long version;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "decided_at")
    private Instant decidedAt;

    protected Settlement() {
    }

    public Settlement(UUID planId, UUID fromUser, UUID toUser, long amountMinor, String currency, UUID proofMediaId,
            String note, Instant now) {
        this.planId = planId;
        this.fromUser = fromUser;
        this.toUser = toUser;
        this.amountMinor = amountMinor;
        this.currency = currency;
        this.proofMediaId = proofMediaId;
        this.note = note;
        this.status = SettlementStatus.PENDING_CONFIRMATION;
        this.createdAt = now.truncatedTo(ChronoUnit.MICROS);
    }

    /** {@code next} comes from {@link SettlementStateMachine}; {@code rejectReason} only for REJECTED. */
    public void decide(SettlementStatus next, String rejectReason, Instant now) {
        this.status = next;
        this.rejectReason = next == SettlementStatus.REJECTED ? rejectReason : null;
        this.decidedAt = now.truncatedTo(ChronoUnit.MICROS);
    }

    public UUID getId() {
        return id;
    }

    public UUID getPlanId() {
        return planId;
    }

    public UUID getFromUser() {
        return fromUser;
    }

    public UUID getToUser() {
        return toUser;
    }

    public long getAmountMinor() {
        return amountMinor;
    }

    public String getCurrency() {
        return currency;
    }

    public SettlementStatus getStatus() {
        return status;
    }
}
