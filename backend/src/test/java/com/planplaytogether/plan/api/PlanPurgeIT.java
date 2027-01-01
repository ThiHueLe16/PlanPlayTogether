package com.planplaytogether.plan.api;

import com.planplaytogether.ApiTestSupport;
import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.plan.PlanPurgedEvent;
import com.planplaytogether.plan.service.PlanPurgeService;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.event.ApplicationEvents;
import org.springframework.test.context.event.RecordApplicationEvents;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/** {@code PlanPurgeJob}'s work, called directly (the schedule is off in tests). */
@RecordApplicationEvents
class PlanPurgeIT extends ApiTestSupport {

    private static final List<String> CHILD_TABLES = List.of("plan_members", "plan_invites", "itinerary_events",
            "chat_messages", "expenses", "expense_splits", "settlements", "media_objects");

    @Autowired
    private PlanPurgeService purger;

    @Autowired
    private ApplicationEvents events;

    @Autowired
    private PlatformTransactionManager transactionManager;

    @Test
    void purgesADuePlanWithAllItsContentAndLeavesATombstone() throws Exception {
        TestUser owner = newUser();
        TestUser member = newUser();
        UUID planId = createPlan(owner, "Alps");
        join(owner, planId, member);
        createInvite(owner, planId, null);
        fillWithContent(planId, owner.id(), member.id());
        postAs(owner, "/api/v1/plans/" + planId + "/guests", "{\"displayName\":\"Kept\"}")
                .andExpect(status().isCreated());
        String removed = com.jayway.jsonpath.JsonPath.read(postAs(owner, "/api/v1/plans/" + planId + "/guests",
                "{\"displayName\":\"Removed\"}").andReturn().getResponse().getContentAsString(), "$.user.id");
        deleteAs(owner, "/api/v1/plans/" + planId + "/guests/" + removed).andExpect(status().isNoContent());
        List<UUID> guests = jdbc.queryForList(
                "SELECT user_id FROM plan_members WHERE plan_id = ? AND added_by IS NOT NULL", UUID.class, planId);
        assertThat(guests).hasSize(2);
        deleteAndExpire(owner, planId);

        assertThat(purger.purgeDue()).isPositive();

        assertThat(count("plans", "id", planId)).isZero();
        for (String table : CHILD_TABLES) {
            assertThat(count(table, "plan_id", planId)).as(table).isZero();
        }
        assertThat(count("users", "id", owner.id())).isOne();
        assertThat(count("users", "id", member.id())).isOne();
        for (UUID guest : guests) {
            assertThat(count("users", "id", guest)).as("a guest of only this plan goes with it").isZero();
        }
        assertThat(count("plan_tombstones", "plan_id", planId)).isOne();
        assertThat(events.stream(PlanPurgedEvent.class)).contains(new PlanPurgedEvent(planId));

        expectError(postAs(owner, "/api/v1/plans/" + planId + "/restore", null), 410, "PLAN_PURGED");
        expectError(postAs(member, "/api/v1/plans/" + planId + "/restore", null), 404, "PLAN_NOT_FOUND");
    }

    @Test
    void keepsActivePlansAndDeletedPlansStillInTheirWindow() throws Exception {
        TestUser owner = newUser();
        UUID active = createPlan(owner, "Active");
        UUID restorable = createPlan(owner, "Restorable");
        deletePlan(owner, restorable, "Restorable").andExpect(status().isOk());

        purger.purgeDue();

        assertThat(count("plans", "id", active)).isOne();
        assertThat(count("plans", "id", restorable)).isOne();
        postAs(owner, "/api/v1/plans/" + restorable + "/restore", null).andExpect(status().isOk());
    }

    @Test
    void tombstonesExpireAfterTheirRetention() {
        TestUser owner = newUser();
        UUID old = UUID.randomUUID();
        UUID recent = UUID.randomUUID();
        jdbc.update("INSERT INTO plan_tombstones (plan_id, deleted_by, purged_at) VALUES (?, ?, now() - interval '91 days')",
                old, owner.id());
        jdbc.update("INSERT INTO plan_tombstones (plan_id, deleted_by, purged_at) VALUES (?, ?, now() - interval '89 days')",
                recent, owner.id());

        purger.purgeDue();

        assertThat(count("plan_tombstones", "plan_id", old)).isZero();
        assertThat(count("plan_tombstones", "plan_id", recent)).isOne();
    }

    @Test
    void aPlanThatCannotBePurgedIsSkippedWithoutBlockingOthers() throws Exception {
        TestUser owner = newUser();
        UUID blocked = createPlan(owner, "Alps");
        UUID other = createPlan(owner, "Alps");
        UUID referencing = createPlan(owner, "Keeps a reference");
        // A chat image in another plan pointing at this plan's media: the deferred FK check fails for `blocked` only.
        jdbc.update("INSERT INTO chat_messages (id, plan_id, sender_id, type, media_id) VALUES (?, ?, ?, 'IMAGE', ?)",
                UUID.randomUUID(), referencing, owner.id(), media(blocked, owner.id(), "CHAT_IMAGE"));
        deleteAndExpire(owner, blocked);
        deleteAndExpire(owner, other);
        jdbc.update("UPDATE plans SET purge_after = purge_after - interval '1 hour' WHERE id = ?", blocked);  // first

        purger.purgeDue();

        assertThat(count("plans", "id", blocked)).isOne();
        assertThat(count("plan_tombstones", "plan_id", blocked)).isZero();
        assertThat(count("plans", "id", other)).isZero();
        assertThat(count("plan_tombstones", "plan_id", other)).isOne();
    }

    @Test
    void aPlanLockedByAnotherTransactionIsSkipped() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner, "Alps");
        deleteAndExpire(owner, planId);
        CountDownLatch locked = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);
        TransactionTemplate tx = new TransactionTemplate(transactionManager);

        try (ExecutorService pool = Executors.newSingleThreadExecutor()) {
            Future<?> holder = pool.submit(() -> tx.executeWithoutResult(status -> {
                jdbc.queryForObject("SELECT id FROM plans WHERE id = ? FOR UPDATE", UUID.class, planId);  // e.g. a restore
                locked.countDown();
                await(release);
            }));
            assertThat(locked.await(10, TimeUnit.SECONDS)).isTrue();

            purger.purgeDue();
            assertThat(count("plans", "id", planId)).isOne();

            release.countDown();
            holder.get(10, TimeUnit.SECONDS);
        }
        purger.purgeDue();
        assertThat(count("plans", "id", planId)).isZero();
    }

    private static void await(CountDownLatch latch) {
        try {
            latch.await(10, TimeUnit.SECONDS);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        }
    }

    private void deleteAndExpire(TestUser owner, UUID planId) throws Exception {
        deletePlan(owner, planId, "Alps").andExpect(status().isOk());
        jdbc.update("UPDATE plans SET purge_after = now() - interval '1 second' WHERE id = ?", planId);
    }

    /** One row in every table that hangs off a plan, wired the way the real modules will write them. */
    private void fillWithContent(UUID planId, UUID owner, UUID member) {
        UUID cover = media(planId, owner, "PLAN_COVER");
        jdbc.update("UPDATE plans SET cover_media_id = ? WHERE id = ?", cover, planId);

        UUID event = UUID.randomUUID();
        jdbc.update("INSERT INTO itinerary_events (id, plan_id, day_date, title, created_by) VALUES (?, ?, '2026-12-12', 'Dinner', ?)",
                event, planId, owner);
        jdbc.update("INSERT INTO event_attendees (event_id, user_id) VALUES (?, ?)", event, member);
        jdbc.update("INSERT INTO event_photos (id, event_id, media_id, uploaded_by) VALUES (?, ?, ?, ?)",
                UUID.randomUUID(), event, media(planId, owner, "EVENT_PHOTO"), owner);

        jdbc.update("INSERT INTO chat_messages (id, plan_id, sender_id, type, body) VALUES (?, ?, ?, 'TEXT', 'Hi')",
                UUID.randomUUID(), planId, member);
        jdbc.update("INSERT INTO chat_messages (id, plan_id, sender_id, type, media_id) VALUES (?, ?, ?, 'IMAGE', ?)",
                UUID.randomUUID(), planId, owner, media(planId, owner, "CHAT_IMAGE"));

        UUID expense = UUID.randomUUID();
        jdbc.update("INSERT INTO expenses (id, plan_id, title, paid_by, original_amount_minor, original_currency, "
                        + "fx_rate, fx_rate_source, amount_minor, currency, split_type, created_by, event_id, receipt_media_id) "
                        + "VALUES (?, ?, 'Dinner', ?, 1000, 'EUR', 1, 'NONE', 1000, 'EUR', 'EQUAL', ?, ?, ?)",
                expense, planId, owner, owner, event, media(planId, owner, "RECEIPT"));
        jdbc.update("INSERT INTO expense_splits (expense_id, user_id, plan_id, paid_by, share_minor) VALUES (?, ?, ?, ?, 500)",
                expense, owner, planId, owner);
        jdbc.update("INSERT INTO expense_splits (expense_id, user_id, plan_id, paid_by, share_minor) VALUES (?, ?, ?, ?, 500)",
                expense, member, planId, owner);

        jdbc.update("INSERT INTO settlements (id, plan_id, from_user, to_user, amount_minor, currency, proof_media_id, status) "
                        + "VALUES (?, ?, ?, ?, 500, 'EUR', ?, 'PENDING_CONFIRMATION')",
                UUID.randomUUID(), planId, member, owner, media(planId, member, "PROOF"));
    }

    private UUID media(UUID planId, UUID owner, String kind) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO media_objects (id, owner_id, plan_id, kind, object_key, content_type, size_bytes, status) "
                + "VALUES (?, ?, ?, ?, ?, 'image/jpeg', 1000, 'READY')", id, owner, planId, kind, "plans/" + planId + "/" + id);
        return id;
    }

    private long count(String table, String column, UUID id) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE " + column + " = ?", Long.class, id);
    }
}
