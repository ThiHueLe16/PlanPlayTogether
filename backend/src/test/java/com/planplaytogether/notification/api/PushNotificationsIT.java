package com.planplaytogether.notification.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.expense.api.ExpenseApiTestSupport;
import com.planplaytogether.notification.domain.PushDevice;
import com.planplaytogether.notification.domain.PushMessage;
import com.planplaytogether.notification.domain.PushResult;
import com.planplaytogether.notification.domain.PushTargetType;
import com.planplaytogether.notification.service.PushDispatchService;
import com.planplaytogether.notification.service.PushQueue;
import com.planplaytogether.notification.service.PushSender;
import java.time.Duration;
import java.time.Instant;
import java.util.HexFormat;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.ThreadLocalRandom;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;
import org.springframework.test.web.servlet.ResultActions;

/** Devices, per-plan mute, and changes becoming pushes through the outbox (contract §12). */
class PushNotificationsIT extends ExpenseApiTestSupport {

    @MockitoSpyBean
    private PushSender sender;
    @Autowired
    private PushDispatchService dispatch;
    @Autowired
    private PushQueue queue;

    @AfterEach
    void resetSender() {
        reset(sender);
    }

    @Test
    void othersMessagesReachMyDevicesButNotMyOwnAndAResendNotifiesOnce() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a, "Lisbon");
        join(a, planId, b);
        register(b, token(), "SANDBOX").andExpect(status().isNoContent());
        register(a, token(), "SANDBOX").andExpect(status().isNoContent());

        String message = "{\"clientMsgId\":\"" + UUID.randomUUID() + "\",\"type\":\"TEXT\",\"body\":\"See you at 8!\"}";
        postAs(a, "/api/v1/plans/" + planId + "/messages", message).andExpect(status().isCreated());
        postAs(a, "/api/v1/plans/" + planId + "/messages", message).andExpect(status().isOk());   // a resend
        await().atMost(Duration.ofSeconds(10)).until(() -> queued(b, planId, "CHAT") == 1);
        assertThat(queued(a, planId, "CHAT")).isZero();   // not to the sender

        dispatch.dispatchDue();

        ArgumentCaptor<PushMessage> sent = ArgumentCaptor.forClass(PushMessage.class);
        verify(sender, atLeastOnce()).send(any(PushDevice.class), sent.capture());
        List<PushMessage> chat = sent.getAllValues().stream()
                .filter(m -> m.planId().equals(planId) && m.targetType() == PushTargetType.CHAT).toList();
        assertThat(chat).singleElement().satisfies(m -> {
            assertThat(m.title()).isEqualTo("Lisbon");
            assertThat(m.body()).endsWith(": See you at 8!");
        });
        assertThat(queued(b, planId, "CHAT")).isZero();   // sent
    }

    @Test
    void aMutedPlanSendsMeNothingWhileOthersStillHear() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        TestUser c = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        join(a, planId, c);
        register(b, token(), "PRODUCTION").andExpect(status().isNoContent());
        register(c, token(), "PRODUCTION").andExpect(status().isNoContent());

        getAs(b, "/api/v1/plans/" + planId + "/notifications").andExpect(jsonPath("$.muted").value(false));
        putAs(b, "/api/v1/plans/" + planId + "/notifications", "{\"muted\":true}")
                .andExpect(status().isOk()).andExpect(jsonPath("$.muted").value(true));
        equalExpense(planId, a, 1855, a, b, c);

        await().atMost(Duration.ofSeconds(10)).until(() -> queued(c, planId, "EXPENSE") == 1);
        assertThat(queued(b, planId, "EXPENSE")).isZero();
    }

    @Test
    void aReplayQueuesNothingTwiceAndARejectedTokenIsForgotten() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        String token = token();
        register(a, token, "SANDBOX").andExpect(status().isNoContent());

        queue.queue(planId, "test:" + planId, Set.of(a.id()), "Hello", PushTargetType.PLAN, null);
        dispatch.dispatchDue();
        queue.queue(planId, "test:" + planId, Set.of(a.id()), "Hello", PushTargetType.PLAN, null);   // after sending
        assertThat(queued(a, planId, "PLAN")).isZero();

        queue.queue(planId, "test-2:" + planId, Set.of(a.id()), "Hello", PushTargetType.PLAN, null);
        doReturn(new PushResult.Unregistered(Instant.now())).when(sender).send(any(), any());
        dispatch.dispatchDue();

        assertThat(devices(token)).isZero();
        assertThat(queued(a, planId, "PLAN")).isZero();
    }

    @Test
    void aFailedSendIsRetriedLater() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        register(a, token(), "SANDBOX").andExpect(status().isNoContent());
        queue.queue(planId, "retry:" + planId, Set.of(a.id()), "Hello", PushTargetType.PLAN, null);

        doReturn(new PushResult.Retry(null)).when(sender).send(any(), any());
        dispatch.dispatchDue();

        assertThat(jdbc.queryForObject("""
                SELECT attempts FROM push_outbox WHERE plan_id = ? AND next_attempt_at > now()""",
                Integer.class, planId)).isEqualTo(1);
    }

    @Test
    void aTokenMovesToWhoeverRegistersItLastWithoutTheirPredecessorsNotifications() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        String token = token();
        register(a, token, "SANDBOX").andExpect(status().isNoContent());
        queue.queue(planId, "for-a:" + planId, Set.of(a.id()), "Private to a", PushTargetType.PLAN, null);

        register(b, token.toUpperCase(), "SANDBOX").andExpect(status().isNoContent());   // the same device
        assertThat(ownerOf(token)).isEqualTo(b.id());
        assertThat(queued(a, planId, "PLAN")).isZero();   // a's notification never reaches b

        unregister(a, token).andExpect(status().isNoContent());   // not a's any more: nothing changes
        assertThat(ownerOf(token)).isEqualTo(b.id());
        unregister(b, token).andExpect(status().isNoContent());
        assertThat(devices(token)).isZero();
    }

    @Test
    void aUserKeepsTheirNewestTenDevices() throws Exception {
        TestUser a = newUser();
        String first = token();
        register(a, first, "SANDBOX").andExpect(status().isNoContent());
        for (int i = 0; i < 10; i++) {
            Thread.sleep(2);   // distinct registration times
            register(a, token(), "SANDBOX").andExpect(status().isNoContent());
        }

        assertThat(jdbc.queryForObject("SELECT count(*) FROM push_devices WHERE user_id = ?", Long.class, a.id()))
                .isEqualTo(10);
        assertThat(devices(first)).isZero();
    }

    @Test
    void badInputAndOutsidersAreRefused() throws Exception {
        TestUser a = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);

        expectFieldError(register(a, "not-a-token", "SANDBOX"), "token");
        expectFieldError(register(a, "abc".repeat(21), "SANDBOX"), "token");   // odd length (63)
        expectError(register(a, token(), "STAGING"), 400, "VALIDATION_FAILED");   // unreadable body
        expectFieldError(putAs(a, "/api/v1/devices", "{\"token\":\"" + token() + "\"}"), "environment");
        expectError(getAs(outsider, "/api/v1/plans/" + planId + "/notifications"), 403, "NOT_PLAN_MEMBER");
        expectError(putAs(outsider, "/api/v1/plans/" + planId + "/notifications", "{\"muted\":true}"),
                403, "NOT_PLAN_MEMBER");
        expectFieldError(putAs(a, "/api/v1/plans/" + planId + "/notifications", "{}"), "muted");
    }

    private ResultActions register(TestUser user, String token, String environment) throws Exception {
        return putAs(user, "/api/v1/devices",
                "{\"token\":\"" + token + "\",\"environment\":\"" + environment + "\"}");
    }

    private ResultActions unregister(TestUser user, String token) throws Exception {
        return postAs(user, "/api/v1/devices/unregister", "{\"token\":\"" + token + "\"}");
    }

    private static String token() {
        byte[] bytes = new byte[32];
        ThreadLocalRandom.current().nextBytes(bytes);
        return HexFormat.of().formatHex(bytes);
    }

    private long queued(TestUser user, UUID planId, String targetType) {
        return jdbc.queryForObject(
                "SELECT count(*) FROM push_outbox WHERE user_id = ? AND plan_id = ? AND target_type = ?", Long.class,
                user.id(), planId, targetType);
    }

    private long devices(String token) {
        return jdbc.queryForObject("SELECT count(*) FROM push_devices WHERE token = ?", Long.class, token);
    }

    private UUID ownerOf(String token) {
        return jdbc.queryForObject("SELECT user_id FROM push_devices WHERE token = ?", UUID.class, token);
    }
}
