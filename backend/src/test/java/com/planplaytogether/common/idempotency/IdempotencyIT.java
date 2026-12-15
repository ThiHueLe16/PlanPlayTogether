package com.planplaytogether.common.idempotency;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.expense.api.ExpenseApiTestSupport;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.mock.web.MockHttpServletResponse;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import tools.jackson.databind.json.JsonMapper;

class IdempotencyIT extends ExpenseApiTestSupport {

    private static final JsonMapper JSON = new JsonMapper();

    @Autowired
    private PlatformTransactionManager transactionManager;

    @Test
    void sameKeyAndBodyReplaysTheFirstResponse() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String json = equalJson("Taxi", owner, 1000, owner);

        MockHttpServletResponse first = createExpense(owner, planId, json, "key-1")
                .andExpect(status().isCreated())
                .andExpect(header().doesNotExist("Idempotent-Replayed"))
                .andReturn().getResponse();
        MockHttpServletResponse replay = createExpense(owner, planId, json, "key-1")
                .andExpect(status().isCreated())
                .andExpect(header().string("Idempotent-Replayed", "true"))
                .andReturn().getResponse();

        // Stored as JSONB: same JSON, key order may differ.
        assertThat(JSON.readTree(replay.getContentAsString())).isEqualTo(JSON.readTree(first.getContentAsString()));
        assertThat(expenseCount(planId)).isEqualTo(1);
        expectError(createExpense(owner, planId, equalJson("Taxi", owner, 1001, owner), "key-1"), 422,
                "IDEMPOTENCY_KEY_REUSED");
    }

    @Test
    void keysArePerUserAndFailuresAreNotStored() throws Exception {
        TestUser owner = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(owner);
        join(owner, planId, b);

        createExpense(owner, planId, equalJson("Taxi", owner, 1000, owner), "shared").andExpect(status().isCreated());
        createExpense(b, planId, equalJson("Taxi", b, 1000, b), "shared").andExpect(status().isCreated());

        // A failed request leaves no trace: the same key may be used again once the body is fixed.
        expectError(createExpense(owner, planId, equalJson("Taxi", owner, 1000), "retry"), 422, "NO_PARTICIPANTS");
        createExpense(owner, planId, equalJson("Taxi", owner, 1000, owner), "retry").andExpect(status().isCreated());
        assertThat(expenseCount(planId)).isEqualTo(3);
    }

    @Test
    void concurrentDuplicatesCreateOneExpense() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String json = equalJson("Taxi", owner, 1000, owner);
        String key = UUID.randomUUID().toString();

        List<Callable<Integer>> calls = new ArrayList<>();
        for (int i = 0; i < 4; i++) {
            calls.add(() -> createExpense(owner, planId, json, key).andReturn().getResponse().getStatus());
        }
        List<Integer> statuses = inParallel(calls);

        assertThat(statuses).allMatch(s -> s == 201 || s == 409).contains(201);
        assertThat(expenseCount(planId)).isEqualTo(1);
    }

    @Test
    void aDuplicateOfASlowRequestGets409() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String json = equalJson("Taxi", owner, 1000, owner);
        CountDownLatch locked = new CountDownLatch(1);
        CountDownLatch release = new CountDownLatch(1);

        try (ExecutorService pool = Executors.newFixedThreadPool(2)) {
            // Hold the plan row so the first request waits inside its transaction, holding the key.
            Future<?> holder = pool.submit(() -> new TransactionTemplate(transactionManager).executeWithoutResult(tx -> {
                jdbc.queryForList("SELECT id FROM plans WHERE id = ? FOR UPDATE", planId);
                locked.countDown();
                await(release);
            }));
            locked.await(5, TimeUnit.SECONDS);
            Future<Integer> first = pool.submit(() -> createExpense(owner, planId, json, "slow")
                    .andReturn().getResponse().getStatus());
            Thread.sleep(300);   // let the first request claim the key

            try {
                expectError(createExpense(owner, planId, json, "slow"), 409, "REQUEST_IN_PROGRESS");
            } finally {
                release.countDown();
            }
            holder.get(5, TimeUnit.SECONDS);
            assertThat(first.get(5, TimeUnit.SECONDS)).isEqualTo(201);
        }
        createExpense(owner, planId, json, "slow")
                .andExpect(status().isCreated())
                .andExpect(header().string("Idempotent-Replayed", "true"));
        assertThat(expenseCount(planId)).isEqualTo(1);
    }

    @Test
    void oversizedBodiesAreRefused() throws Exception {
        TestUser owner = newUser();
        UUID planId = createPlan(owner);
        String huge = equalJson("Taxi", owner, 1000, owner).replace("\"Taxi\"",
                "\"Taxi\",\"padding\":\"" + "x".repeat(IdempotencyFilter.MAX_BODY_BYTES) + "\"");

        expectFieldError(createExpense(owner, planId, huge), "body");
        assertThat(expenseCount(planId)).isZero();
    }

    private static void await(CountDownLatch latch) {
        try {
            latch.await(10, TimeUnit.SECONDS);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        }
    }

    private long expenseCount(UUID planId) {
        return jdbc.queryForObject("SELECT count(*) FROM expenses WHERE plan_id = ?", Long.class, planId);
    }
}
