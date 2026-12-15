package com.planplaytogether;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.util.HashMap;
import java.util.Map;
import java.util.UUID;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.testcontainers.junit.jupiter.Container;
import org.testcontainers.junit.jupiter.Testcontainers;
import org.testcontainers.postgresql.PostgreSQLContainer;

/**
 * Checks the integrity rules enforced by the Flyway schema itself (CHECKs, composite FKs, partial unique
 * indexes) and the shape of the balance aggregate query. No Spring context: plain Flyway + JDBC.
 * Each test runs in a transaction that is rolled back.
 */
@Tag("integration")
@Testcontainers
class DatabaseSchemaIT {

    @Container
    static final PostgreSQLContainer POSTGRES = new PostgreSQLContainer("postgres:16-alpine");

    private Connection db;
    private UUID planId;
    private final UUID a = UUID.randomUUID();
    private final UUID b = UUID.randomUUID();
    private final UUID c = UUID.randomUUID();
    private final UUID d = UUID.randomUUID();
    private final UUID outsider = UUID.randomUUID();

    @BeforeAll
    static void migrate() {
        var result = Flyway.configure()
                .dataSource(POSTGRES.getJdbcUrl(), POSTGRES.getUsername(), POSTGRES.getPassword())
                .load()
                .migrate();
        assertThat(result.success).isTrue();
    }

    @BeforeEach
    void seedPlanWithFourMembers() throws SQLException {
        db = DriverManager.getConnection(POSTGRES.getJdbcUrl(), POSTGRES.getUsername(), POSTGRES.getPassword());
        db.setAutoCommit(false);
        for (UUID user : new UUID[] {a, b, c, d, outsider}) {
            exec("INSERT INTO users (id, email) VALUES (?, ?)", user, user + "@example.test");
        }
        planId = UUID.randomUUID();
        exec("INSERT INTO plans (id, title, start_date, end_date, currency, created_by) "
                + "VALUES (?, 'Munich Weekend', DATE '2026-12-12', DATE '2026-12-14', 'EUR', ?)", planId, a);
        exec("INSERT INTO plan_members (plan_id, user_id, role) VALUES (?, ?, 'OWNER')", planId, a);
        for (UUID member : new UUID[] {b, c, d}) {
            exec("INSERT INTO plan_members (plan_id, user_id, role) VALUES (?, ?, 'MEMBER')", planId, member);
        }
    }

    @AfterEach
    void rollback() throws SQLException {
        db.rollback();
        db.close();
    }

    // --- balances ------------------------------------------------------------------------------------

    @Test
    void nonParticipantHasNoSplitRowAndOwesNothing() throws SQLException {
        // A pays EUR 45.00 for A, B, C. D did not take part.
        UUID expense = insertEurExpense(a, 4500);
        insertSplit(expense, a, a, 1500);
        insertSplit(expense, b, a, 1500);
        insertSplit(expense, c, a, 1500);

        Map<String, Long> owed = balanceAggregate();

        assertThat(owed).containsExactlyInAnyOrderEntriesOf(Map.of(
                b + "->" + a, 1500L,
                c + "->" + a, 1500L));
        assertThat(owed.keySet()).noneMatch(pair -> pair.contains(d.toString()));
    }

    @Test
    void softDeletedExpenseDropsOutOfBalances() throws SQLException {
        UUID expense = insertEurExpense(a, 1000);
        insertSplit(expense, b, a, 1000);

        exec("UPDATE expenses SET deleted_at = now() WHERE id = ?", expense);

        assertThat(balanceAggregate()).isEmpty();
    }

    // --- FX snapshot and plan currency ---------------------------------------------------------------

    @Test
    void foreignCurrencyExpenseNeedsSuggestedOrManualRate() {
        assertThatThrownBy(() -> insertExpense(a, 3000, "JPY", "0.0062", "NONE", 1860))
                .hasMessageContaining("expenses_fx_consistent");
    }

    @Test
    void suggestedRateNeedsAsOfTime() {
        assertThatThrownBy(() -> insertExpense(a, 3000, "JPY", "0.0062", "SUGGESTED", 1860))
                .hasMessageContaining("expenses_suggested_rate_dated");
    }

    @Test
    void foreignCurrencyExpenseStoresRateSnapshot() throws SQLException {
        UUID expense = insertExpense(a, 3000, "JPY", "0.0062", "MANUAL", 1860);

        try (var rs = query("SELECT fx_rate::text, amount_minor, currency FROM expenses WHERE id = ?", expense)) {
            assertThat(rs.next()).isTrue();
            assertThat(rs.getString(1)).isEqualTo("0.00620000");
            assertThat(rs.getLong(2)).isEqualTo(1860L);
            assertThat(rs.getString(3)).isEqualTo("EUR");
        }
    }

    @Test
    void sameCurrencyExpenseMustUseRateOne() {
        assertThatThrownBy(() -> insertExpense(a, 1000, "EUR", "1.1", "MANUAL", 1100))
                .hasMessageContaining("expenses_fx_consistent");
    }

    @Test
    void storedAmountMustBeInPlanCurrency() {
        assertThatThrownBy(() -> exec("INSERT INTO expenses (id, plan_id, title, paid_by, original_amount_minor, "
                        + "original_currency, fx_rate, fx_rate_source, amount_minor, currency, split_type, created_by) "
                        + "VALUES (?, ?, 'Taxi', ?, 1000, 'USD', 1, 'NONE', 1000, 'USD', 'EQUAL', ?)",
                UUID.randomUUID(), planId, a, a))
                .hasMessageContaining("expenses_plan_currency_fk");
    }

    @Test
    void planCurrencyIsLockedOnceExpensesExist() throws SQLException {
        insertEurExpense(a, 1000);
        assertThatThrownBy(() -> exec("UPDATE plans SET currency = 'USD' WHERE id = ?", planId))
                .hasMessageContaining("expenses_plan_currency_fk");
    }

    // --- splits and membership -----------------------------------------------------------------------

    @Test
    void changingPayerCascadesToDenormalizedSplits() throws SQLException {
        UUID expense = insertEurExpense(a, 1000);
        insertSplit(expense, b, a, 1000);

        exec("UPDATE expenses SET paid_by = ? WHERE id = ?", c, expense);

        try (var rs = query("SELECT paid_by FROM expense_splits WHERE expense_id = ?", expense)) {
            assertThat(rs.next()).isTrue();
            assertThat(rs.getObject(1, UUID.class)).isEqualTo(c);
        }
    }

    @Test
    void splitPayerMustMatchExpense() throws SQLException {
        UUID expense = insertEurExpense(a, 1000);
        assertThatThrownBy(() -> insertSplit(expense, b, b, 1000))
                .hasMessageContaining("expense_splits_expense_fk");
    }

    @Test
    void splitPlanMustMatchExpense() throws SQLException {
        UUID expense = insertEurExpense(a, 1000);
        UUID otherPlan = UUID.randomUUID();
        exec("INSERT INTO plans (id, title, start_date, end_date, currency, created_by) "
                + "VALUES (?, 'Other', DATE '2026-12-12', DATE '2026-12-12', 'EUR', ?)", otherPlan, a);
        exec("INSERT INTO plan_members (plan_id, user_id, role) VALUES (?, ?, 'OWNER')", otherPlan, a);
        exec("INSERT INTO plan_members (plan_id, user_id, role) VALUES (?, ?, 'MEMBER')", otherPlan, b);

        assertThatThrownBy(() -> exec("INSERT INTO expense_splits (expense_id, user_id, plan_id, paid_by, share_minor) "
                        + "VALUES (?, ?, ?, ?, 1000)", expense, b, otherPlan, a))
                .hasMessageContaining("expense_splits_expense_fk");
    }

    @Test
    void participantMustBePlanMember() throws SQLException {
        UUID expense = insertEurExpense(a, 1000);
        assertThatThrownBy(() -> insertSplit(expense, outsider, a, 1000))
                .hasMessageContaining("expense_splits_participant_member_fk");
    }

    @Test
    void payerMustBePlanMember() {
        assertThatThrownBy(() -> insertEurExpense(outsider, 1000))
                .hasMessageContaining("expenses_payer_member_fk");
    }

    @Test
    void planHasExactlyOneActiveOwner() {
        assertThatThrownBy(() -> exec("UPDATE plan_members SET role = 'OWNER' WHERE plan_id = ? AND user_id = ?", planId, b))
                .hasMessageContaining("plan_members_one_active_owner_idx");
    }

    // --- settlements ---------------------------------------------------------------------------------

    @Test
    void settlementPartiesMustDiffer() throws SQLException {
        UUID proof = insertProof();
        assertThatThrownBy(() -> insertPendingSettlement(a, a, proof))
                .hasMessageContaining("settlements_distinct_parties");
    }

    @Test
    void onlyOnePendingSettlementPerPairInEitherDirection() throws SQLException {
        UUID proof = insertProof();
        insertPendingSettlement(b, a, proof);

        assertThatThrownBy(() -> insertPendingSettlement(a, b, proof))
                .hasMessageContaining("settlements_one_pending_per_pair_idx");
    }

    @Test
    void newPendingSettlementAllowedAfterPreviousIsDecided() throws SQLException {
        UUID proof = insertProof();
        UUID first = insertPendingSettlement(b, a, proof);
        exec("UPDATE settlements SET status = 'REJECTED', reject_reason = 'Wrong amount', decided_at = now() WHERE id = ?", first);

        insertPendingSettlement(b, a, proof);
    }

    // --- purge --------------------------------------------------------------------------------------

    @Test
    void planPurgeRequiresDeferredConstraintsThenRemovesEverything() throws SQLException {
        UUID expense = insertEurExpense(a, 1000);
        insertSplit(expense, b, a, 1000);
        insertPendingSettlement(b, a, insertProof());

        // Without deferral the cascade trips the membership FKs mid-statement (what PlanPurgeJob must avoid).
        exec("SAVEPOINT before_purge");
        assertThatThrownBy(() -> exec("DELETE FROM plans WHERE id = ?", planId))
                .hasMessageContaining("_member_fk");
        exec("ROLLBACK TO SAVEPOINT before_purge");

        exec("SET CONSTRAINTS ALL DEFERRED");
        exec("DELETE FROM plans WHERE id = ?", planId);
        exec("SET CONSTRAINTS ALL IMMEDIATE");   // runs the deferred checks now, as COMMIT would

        try (var rs = query("SELECT (SELECT count(*) FROM expenses WHERE plan_id = ?) + (SELECT count(*) FROM expense_splits WHERE plan_id = ?)"
                + " + (SELECT count(*) FROM settlements WHERE plan_id = ?) + (SELECT count(*) FROM media_objects WHERE plan_id = ?)"
                + " + (SELECT count(*) FROM plan_members WHERE plan_id = ?)", planId, planId, planId, planId, planId)) {
            assertThat(rs.next()).isTrue();
            assertThat(rs.getLong(1)).isZero();
        }
    }

    // --- chat ----------------------------------------------------------------------------------------

    @Test
    void systemMessageFromSameDomainEventIsStoredOnce() throws SQLException {
        UUID sourceEvent = UUID.randomUUID();
        String sql = "INSERT INTO chat_messages (id, plan_id, type, body, source_event_id) VALUES (?, ?, 'SYSTEM', 'Maya logged €48.00', ?)";
        exec(sql, UUID.randomUUID(), planId, sourceEvent);

        assertThatThrownBy(() -> exec(sql, UUID.randomUUID(), planId, sourceEvent))
                .hasMessageContaining("chat_messages_source_event_id_key");
    }

    // ---------------------------------------------------------------------------------------------

    /** The same aggregate the expense module will use: debtor -> creditor totals for non-deleted expenses. */
    private Map<String, Long> balanceAggregate() throws SQLException {
        Map<String, Long> result = new HashMap<>();
        try (var rs = query("SELECT s.user_id, s.paid_by, SUM(s.share_minor) FROM expense_splits s "
                + "JOIN expenses e ON e.id = s.expense_id "
                + "WHERE s.plan_id = ? AND e.deleted_at IS NULL AND s.user_id <> s.paid_by "
                + "GROUP BY s.user_id, s.paid_by", planId)) {
            while (rs.next()) {
                result.put(rs.getObject(1, UUID.class) + "->" + rs.getObject(2, UUID.class), rs.getLong(3));
            }
        }
        return result;
    }

    private UUID insertEurExpense(UUID payer, long amountMinor) throws SQLException {
        return insertExpense(payer, amountMinor, "EUR", "1", "NONE", amountMinor);
    }

    private UUID insertExpense(UUID payer, long originalMinor, String originalCurrency, String rate, String source,
                               long amountMinor) throws SQLException {
        UUID id = UUID.randomUUID();
        exec("INSERT INTO expenses (id, plan_id, title, paid_by, original_amount_minor, original_currency, fx_rate, "
                + "fx_rate_source, amount_minor, currency, split_type, created_by) "
                + "VALUES (?, ?, 'Dinner', ?, ?, ?, ?::numeric, ?, ?, 'EUR', 'EQUAL', ?)",
                id, planId, payer, originalMinor, originalCurrency, rate, source, amountMinor, payer);
        return id;
    }

    private void insertSplit(UUID expense, UUID user, UUID payer, long shareMinor) throws SQLException {
        exec("INSERT INTO expense_splits (expense_id, user_id, plan_id, paid_by, share_minor) VALUES (?, ?, ?, ?, ?)",
                expense, user, planId, payer, shareMinor);
    }

    private UUID insertProof() throws SQLException {
        UUID proof = UUID.randomUUID();
        exec("INSERT INTO media_objects (id, owner_id, plan_id, kind, object_key, content_type, size_bytes) "
                + "VALUES (?, ?, ?, 'PROOF', ?, 'image/png', 100)", proof, a, planId, "proof/" + proof);
        return proof;
    }

    private UUID insertPendingSettlement(UUID from, UUID to, UUID proof) throws SQLException {
        UUID id = UUID.randomUUID();
        exec("INSERT INTO settlements (id, plan_id, from_user, to_user, amount_minor, currency, proof_media_id, status) "
                + "VALUES (?, ?, ?, ?, 100, 'EUR', ?, 'PENDING_CONFIRMATION')", id, planId, from, to, proof);
        return id;
    }

    private void exec(String sql, Object... params) throws SQLException {
        try (PreparedStatement ps = prepare(sql, params)) {
            ps.executeUpdate();
        }
    }

    private ResultSet query(String sql, Object... params) throws SQLException {
        PreparedStatement ps = prepare(sql, params);
        ps.closeOnCompletion();
        return ps.executeQuery();
    }

    private PreparedStatement prepare(String sql, Object... params) throws SQLException {
        PreparedStatement ps = db.prepareStatement(sql);
        for (int i = 0; i < params.length; i++) {
            ps.setObject(i + 1, params[i]);
        }
        return ps;
    }
}
