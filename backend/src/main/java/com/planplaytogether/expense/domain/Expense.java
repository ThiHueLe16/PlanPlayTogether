package com.planplaytogether.expense.domain;

import com.planplaytogether.common.money.FxRate;
import com.planplaytogether.common.money.FxRateSource;
import com.planplaytogether.common.money.FxSnapshot;
import com.planplaytogether.common.money.Money;
import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import jakarta.persistence.Version;
import java.math.BigDecimal;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import org.hibernate.annotations.DynamicUpdate;
import org.hibernate.annotations.JdbcTypeCode;
import org.hibernate.annotations.UuidGenerator;
import org.hibernate.type.SqlTypes;

/**
 * An expense (table {@code expenses}) with its FX snapshot: what was paid ({@code original_*}), the rate used and the
 * converted {@code amount_minor} in plan currency, fixed when saved (CLAUDE.md rule 4). Its split rows live in
 * {@code expense_splits}. Soft-deleted via {@code deleted_at}; {@code @Version} for PATCH.
 */
@Entity
@DynamicUpdate
@Table(name = "expenses")
public class Expense {

    @Id
    @GeneratedValue
    @UuidGenerator(style = UuidGenerator.Style.VERSION_7)
    private UUID id;

    @Column(name = "plan_id", nullable = false, updatable = false)
    private UUID planId;

    @Column(name = "event_id")
    private UUID eventId;

    @Column(nullable = false, length = 120)
    private String title;

    @Column(name = "paid_by", nullable = false)
    private UUID paidBy;

    @Column(name = "original_amount_minor", nullable = false)
    private long originalAmountMinor;

    @JdbcTypeCode(SqlTypes.CHAR)
    @Column(name = "original_currency", nullable = false, length = 3)
    private String originalCurrency;

    @Column(name = "fx_rate", nullable = false, precision = 18, scale = 8)
    private BigDecimal fxRate;

    @Enumerated(EnumType.STRING)
    @Column(name = "fx_rate_source", nullable = false, length = 10)
    private FxRateSource fxRateSource;

    @Column(name = "fx_rate_as_of")
    private Instant fxRateAsOf;

    @Column(name = "amount_minor", nullable = false)
    private long amountMinor;

    @JdbcTypeCode(SqlTypes.CHAR)
    @Column(nullable = false, length = 3)
    private String currency;

    @Enumerated(EnumType.STRING)
    @Column(name = "split_type", nullable = false, length = 10)
    private SplitType splitType;

    @Column(name = "receipt_media_id")
    private UUID receiptMediaId;

    @Column(name = "created_by", nullable = false, updatable = false)
    private UUID createdBy;

    @Version
    private long version;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    @Column(name = "deleted_at")
    private Instant deletedAt;

    protected Expense() {
    }

    public Expense(UUID planId, ExpenseTerms terms, ExpenseDetails details, UUID createdBy, Instant now) {
        this.planId = planId;
        this.createdBy = createdBy;
        this.createdAt = now.truncatedTo(ChronoUnit.MICROS);
        assignTerms(terms);
        assignDetails(details);
        this.updatedAt = this.createdAt;
    }

    /** Money, payer and split type; the split rows are replaced by the caller. */
    public void changeTerms(ExpenseTerms terms, Instant now) {
        assignTerms(terms);
        this.updatedAt = now;
    }

    public void changeDetails(ExpenseDetails details, Instant now) {
        assignDetails(details);
        this.updatedAt = now;
    }

    /**
     * Expenses cannot be restored, so the receipt is dropped with it.
     *
     * @return the receipt media id to release (after flushing), or null
     */
    public UUID softDelete(Instant now) {
        UUID receipt = receiptMediaId;
        this.receiptMediaId = null;
        this.deletedAt = now;
        this.updatedAt = now;
        return receipt;
    }

    private void assignTerms(ExpenseTerms terms) {
        this.paidBy = terms.paidBy();
        this.originalAmountMinor = terms.snapshot().original().amountMinor();
        this.originalCurrency = terms.snapshot().original().currency();
        this.fxRate = terms.snapshot().rate().value();
        this.fxRateSource = terms.snapshot().rate().source();
        this.fxRateAsOf = terms.snapshot().rate().asOf();
        this.amountMinor = terms.snapshot().converted().amountMinor();
        this.currency = terms.snapshot().converted().currency();
        this.splitType = terms.splitType();
    }

    private void assignDetails(ExpenseDetails details) {
        this.title = details.title();
        this.eventId = details.eventId();
        this.receiptMediaId = details.receiptMediaId();
    }

    /** Moves the expense to plan level (its event is being deleted); bumps {@code version}. */
    public void unlinkEvent(Instant now) {
        this.eventId = null;
        this.updatedAt = now;
    }

    /** The stored terms, with the given split rows (in {@link UserIdOrder}). */
    public ExpenseTerms terms(List<SplitShare> shares) {
        FxRate rate = new FxRate(fxRate, fxRateSource, fxRateAsOf);
        return new ExpenseTerms(paidBy, new FxSnapshot(Money.of(originalAmountMinor, originalCurrency), rate,
                Money.of(amountMinor, currency)), splitType, shares);
    }

    public ExpenseDetails details() {
        return new ExpenseDetails(title, eventId, receiptMediaId);
    }

    public UUID getId() {
        return id;
    }

    public UUID getPlanId() {
        return planId;
    }

    public UUID getPaidBy() {
        return paidBy;
    }

    public long getOriginalAmountMinor() {
        return originalAmountMinor;
    }

    public String getOriginalCurrency() {
        return originalCurrency;
    }

    public BigDecimal getFxRate() {
        return fxRate;
    }

    public FxRateSource getFxRateSource() {
        return fxRateSource;
    }

    public Instant getFxRateAsOf() {
        return fxRateAsOf;
    }

    public long getAmountMinor() {
        return amountMinor;
    }

    public String getCurrency() {
        return currency;
    }

    public SplitType getSplitType() {
        return splitType;
    }

    public UUID getCreatedBy() {
        return createdBy;
    }

    public long getVersion() {
        return version;
    }
}
