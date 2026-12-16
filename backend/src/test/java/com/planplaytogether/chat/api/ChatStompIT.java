package com.planplaytogether.chat.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.ApiTestSupport;
import com.planplaytogether.chat.service.StompSessionSweeper;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.lang.reflect.Type;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.time.Instant;
import com.jayway.jsonpath.JsonPath;
import java.util.ArrayList;
import java.util.Date;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.messaging.converter.ByteArrayMessageConverter;
import org.springframework.messaging.converter.CompositeMessageConverter;
import org.springframework.messaging.converter.JacksonJsonMessageConverter;
import org.springframework.messaging.simp.SimpMessageHeaderAccessor;
import org.springframework.messaging.simp.SimpMessageType;
import org.springframework.messaging.simp.broker.SimpleBrokerMessageHandler;
import org.springframework.messaging.simp.stomp.StompFrameHandler;
import org.springframework.messaging.simp.stomp.StompHeaders;
import org.springframework.messaging.simp.stomp.StompSession;
import org.springframework.messaging.simp.stomp.StompSessionHandlerAdapter;
import org.springframework.messaging.support.MessageBuilder;
import org.springframework.web.socket.TextMessage;
import org.springframework.web.socket.WebSocketHttpHeaders;
import org.springframework.web.socket.WebSocketSession;
import org.springframework.web.socket.handler.TextWebSocketHandler;
import org.springframework.web.socket.client.standard.StandardWebSocketClient;
import org.springframework.web.socket.messaging.WebSocketStompClient;

@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
class ChatStompIT extends ApiTestSupport {

    private static final long WAIT_SECONDS = 5;

    @LocalServerPort
    private int port;

    @Value("${ppt.jwt.secret}")
    private String jwtSecret;

    @Autowired
    private SimpleBrokerMessageHandler broker;

    @Autowired
    private StompSessionSweeper sweeper;

    private final List<StompSession> sessions = new ArrayList<>();
    private final List<WebSocketSession> rawSockets = new ArrayList<>();

    /** One STOMP connection: ERROR frames land in {@code errors} (their {@code message} header). */
    private record Connection(StompSession session, BlockingQueue<String> errors) {
    }

    @AfterEach
    void disconnect() {
        sessions.stream().filter(StompSession::isConnected).forEach(StompSession::disconnect);
        for (WebSocketSession socket : rawSockets) {
            try {
                socket.close();
            } catch (Exception ignored) {
                // already closed by the server
            }
        }
    }

    @Test
    void connectNeedsAValidToken() throws Exception {
        assertThat(connectRefused(null)).isEqualTo("UNAUTHENTICATED");
        assertThat(connectRefused("not-a-jwt")).isEqualTo("UNAUTHENTICATED");
        assertThat(connectRefused(token(newUser().id(), Instant.now().minusSeconds(5)))).isEqualTo("TOKEN_EXPIRED");
    }

    @Test
    void membersReceiveMessagesSentOverStompAndRest() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection ca = connect(a.token());
        Connection cb = connect(b.token());
        BlockingQueue<Map<String, Object>> toA = subscribe(ca, "/topic/plans/" + planId + "/messages");
        BlockingQueue<Map<String, Object>> toB = subscribe(cb, "/topic/plans/" + planId + "/messages");
        awaitSubscribers("/topic/plans/" + planId + "/messages", 2);

        UUID clientMsgId = UUID.randomUUID();
        ca.session().send("/app/plans/" + planId + "/messages",
                Map.of("clientMsgId", clientMsgId, "type", "TEXT", "body", "Hello over STOMP"));
        Map<String, Object> received = nextMemberMessage(toB);
        assertThat(received).containsEntry("body", "Hello over STOMP")
                .containsEntry("clientMsgId", clientMsgId.toString()).containsEntry("type", "TEXT");
        assertThat(((Map<?, ?>) received.get("sender")).get("id")).isEqualTo(a.id().toString());
        assertThat(nextMemberMessage(toA)).containsEntry("id", received.get("id"));   // the sender gets its echo

        postAs(b, "/api/v1/plans/" + planId + "/messages", """
                {"clientMsgId":"%s","type":"TEXT","body":"Hello over REST"}""".formatted(UUID.randomUUID()))
                .andExpect(status().isCreated());
        assertThat(nextMemberMessage(toA)).containsEntry("body", "Hello over REST");
    }

    @Test
    void aRefusedMessageIsReportedToTheSenderOnly() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        Connection ca = connect(a.token());
        BlockingQueue<Map<String, Object>> errors = subscribe(ca, "/user/queue/errors");
        BlockingQueue<Map<String, Object>> messages = subscribe(ca, "/topic/plans/" + planId + "/messages");
        awaitSubscribers("/topic/plans/" + planId + "/messages", 1);

        UUID clientMsgId = UUID.randomUUID();
        ca.session().send("/app/plans/" + planId + "/messages",
                Map.of("clientMsgId", clientMsgId, "type", "TEXT", "body", "   "));
        Map<String, Object> error = next(errors);
        assertThat(error).containsEntry("code", "VALIDATION_FAILED");
        assertThat(((Map<?, ?>) error.get("details")).get("clientMsgId")).isEqualTo(clientMsgId.toString());

        ca.session().send("/app/plans/" + planId + "/messages", Map.of("type", "TEXT", "body", "no id"));
        assertThat(next(errors)).containsEntry("code", "VALIDATION_FAILED");

        // The connection survives.
        ca.session().send("/app/plans/" + planId + "/messages",
                Map.of("clientMsgId", UUID.randomUUID(), "type", "TEXT", "body", "still here"));
        assertThat(next(messages)).containsEntry("body", "still here");
        assertThat(ca.errors()).isEmpty();
    }

    @Test
    void onlyActiveMembersMaySubscribeAndOnlyToPlanTopics() throws Exception {
        TestUser a = newUser();
        TestUser outsider = newUser();
        UUID planId = createPlan(a);

        Connection co = connect(outsider.token());
        subscribe(co, "/topic/plans/" + planId + "/messages");
        assertThat(co.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("NOT_PLAN_MEMBER");

        Connection ca = connect(a.token());
        subscribe(ca, "/topic/everything");
        assertThat(ca.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("FORBIDDEN");

        Connection ca2 = connect(a.token());
        subscribe(ca2, "/queue/errors-user" + ca2.session().getSessionId());
        assertThat(ca2.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("FORBIDDEN");

        Connection ca3 = connect(a.token());
        subscribe(ca3, "/user/" + outsider.id() + "/queue/errors");
        assertThat(ca3.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("FORBIDDEN");
    }

    @Test
    void serverOnlyCommandsAreRefusedEvenAsRawFrames() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection cb = connect(b.token());
        BlockingQueue<Map<String, Object>> toB = subscribe(cb, "/topic/plans/" + planId + "/messages");
        awaitSubscribers("/topic/plans/" + planId + "/messages", 1);
        drain(toB, Duration.ofMillis(500));
        String forged = "MESSAGE\ndestination:/topic/plans/" + planId + "/messages\nsubscription:x\nmessage-id:1\n"
                + "content-type:application/json\n\n{\"id\":\"" + UUID.randomUUID() + "\",\"body\":\"forged\"}";

        RawSocket anonymous = raw();
        anonymous.send(forged);
        assertThat(anonymous.nextFrame()).startsWith("ERROR").contains("message:FORBIDDEN");

        RawSocket member = raw();
        member.send(connectFrame(a.token()));
        assertThat(member.nextFrame()).startsWith("CONNECTED");
        member.send(forged);
        assertThat(member.nextFrame()).startsWith("ERROR").contains("message:FORBIDDEN");

        RawSocket acker = raw();
        acker.send(connectFrame(a.token()));
        assertThat(acker.nextFrame()).startsWith("CONNECTED");
        acker.send("ACK\nid:1\n\n");
        assertThat(acker.nextFrame()).startsWith("ERROR").contains("message:FORBIDDEN");

        assertThat(toB.poll(1, TimeUnit.SECONDS)).isNull();
    }

    @Test
    void aSecondConnectAndReusedSubscriptionIdsAreRefused() throws Exception {
        TestUser a = newUser();
        TestUser other = newUser();
        UUID p1 = createPlan(a);
        UUID p2 = createPlan(a);

        RawSocket twice = raw();
        twice.send(connectFrame(a.token()));
        assertThat(twice.nextFrame()).startsWith("CONNECTED");
        twice.send(connectFrame(other.token()));
        assertThat(twice.nextFrame()).startsWith("ERROR").contains("message:FORBIDDEN");

        RawSocket reuse = raw();
        reuse.send(connectFrame(a.token()));
        assertThat(reuse.nextFrame()).startsWith("CONNECTED");
        reuse.send("SUBSCRIBE\nid:s1\ndestination:/topic/plans/" + p1 + "/messages\n\n");
        reuse.send("SUBSCRIBE\nid:s1\ndestination:/topic/plans/" + p2 + "/messages\n\n");
        assertThat(reuse.nextFrame()).startsWith("ERROR").contains("message:FORBIDDEN");
    }

    @Test
    void leavingOrDeletingThePlanDropsSubscriptions() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a, "Trip to drop");
        join(a, planId, b);
        String messages = "/topic/plans/" + planId + "/messages";
        String activity = "/topic/plans/" + planId + "/activity";

        Connection cb = connect(b.token());
        BlockingQueue<Map<String, Object>> errorsB = subscribe(cb, "/user/queue/errors");
        subscribe(cb, messages);
        awaitSubscribers(messages, 1);
        postAs(b, "/api/v1/plans/" + planId + "/leave", null).andExpect(status().isNoContent());
        assertThat(next(errorsB)).containsEntry("code", "NOT_PLAN_MEMBER");
        awaitSubscribers(messages, 0);

        Connection ca = connect(a.token());
        BlockingQueue<Map<String, Object>> errorsA = subscribe(ca, "/user/queue/errors");
        subscribe(ca, messages);
        subscribe(ca, activity);
        awaitSubscribers(messages, 1);
        awaitSubscribers(activity, 1);
        deletePlan(a, planId, "Trip to drop").andExpect(status().isOk());
        assertThat(next(errorsA)).containsEntry("code", "NOT_PLAN_MEMBER");
        awaitSubscribers(messages, 0);
        awaitSubscribers(activity, 0);
        assertThat(ca.session().isConnected()).isTrue();
    }

    @Test
    void clientsCannotPublishToBrokerTopicsDirectly() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection cb = connect(b.token());
        BlockingQueue<Map<String, Object>> toB = subscribe(cb, "/topic/plans/" + planId + "/messages");
        awaitSubscribers("/topic/plans/" + planId + "/messages", 1);
        drain(toB, Duration.ofSeconds(1));   // "b joined" from the async listener

        Connection ca = connect(a.token());
        ca.session().send("/topic/plans/" + planId + "/messages",
                Map.of("id", UUID.randomUUID(), "type", "TEXT", "body", "forged"));
        assertThat(ca.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("FORBIDDEN");
        assertThat(toB.poll(1, TimeUnit.SECONDS)).isNull();
    }

    @Test
    void typingIsSignalledAtMostOncePerInterval() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection cb = connect(b.token());
        BlockingQueue<Map<String, Object>> activity = subscribe(cb, "/topic/plans/" + planId + "/activity");
        awaitSubscribers("/topic/plans/" + planId + "/activity", 1);
        drain(activity, Duration.ofSeconds(1));   // "b joined" signals from the async listener

        Connection ca = connect(a.token());
        ca.session().send("/app/plans/" + planId + "/typing", Map.of());
        ca.session().send("/app/plans/" + planId + "/typing", Map.of());
        Map<String, Object> typing = next(activity);
        assertThat(typing).containsEntry("type", "TYPING");
        assertThat(((Map<?, ?>) typing.get("actor")).get("id")).isEqualTo(a.id().toString());
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();
    }

    @Test
    void domainEventsAreSignalledOnTheActivityTopic() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection ca = connect(a.token());
        BlockingQueue<Map<String, Object>> activity = subscribe(ca, "/topic/plans/" + planId + "/activity");
        awaitSubscribers("/topic/plans/" + planId + "/activity", 1);
        drain(activity, Duration.ofSeconds(1));

        createExpenseJson(a, planId);
        List<Object> types = new ArrayList<>();
        types.add(next(activity).get("type"));
        types.add(next(activity).get("type"));
        assertThat(types).containsExactlyInAnyOrder("EXPENSE_CHANGED", "BALANCES_CHANGED");
    }

    @Test
    void expenseEditsAndDeletesAndEventChangesAreSignalled() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        Connection ca = connect(a.token());
        BlockingQueue<Map<String, Object>> activity = subscribe(ca, "/topic/plans/" + planId + "/activity");
        awaitSubscribers("/topic/plans/" + planId + "/activity", 1);
        String expenseId = JsonPath.read(createExpenseJson(a, planId), "$.id");
        assertThat(signals(activity, 2)).containsExactlyInAnyOrder("EXPENSE_CHANGED:" + expenseId, "BALANCES_CHANGED");
        String expenseUrl = "/api/v1/expenses/" + expenseId;

        patchAs(a, expenseUrl, expenseJson(a, "Cab", 1000, 0)).andExpect(status().isOk());
        assertThat(signals(activity, 1)).containsExactly("EXPENSE_CHANGED:" + expenseId);   // title only
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();
        patchAs(a, expenseUrl, expenseJson(a, "Cab", 1000, 1)).andExpect(status().isOk());   // no change, no signal
        patchAs(a, expenseUrl, expenseJson(a, "Cab", 1500, 1)).andExpect(status().isOk());
        assertThat(signals(activity, 2)).containsExactlyInAnyOrder("EXPENSE_CHANGED:" + expenseId, "BALANCES_CHANGED");
        deleteAs(a, expenseUrl).andExpect(status().isNoContent());
        assertThat(signals(activity, 2)).containsExactlyInAnyOrder("EXPENSE_CHANGED:" + expenseId, "BALANCES_CHANGED");

        String eventId = JsonPath.read(postAs(a, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString(), "$.id");
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);
        patchAs(a, "/api/v1/events/" + eventId, "{\"title\":\"Boat trip\",\"version\":0}")
                .andExpect(status().isOk());
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);
        postAs(a, "/api/v1/events/" + eventId + "/photos", "{\"mediaId\":\"" + upload(a, "EVENT_PHOTO") + "\"}")
                .andExpect(status().isCreated());
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);


        // Deleting the event with its expenses: one set of signals, whatever the number of expenses.
        for (String title : List.of("Tickets", "Snacks")) {
            postExpense(a, planId, linkedExpenseJson(a, title, eventId));
            signals(activity, 2);
        }
        deleteAs(a, "/api/v1/events/" + eventId + "?deleteExpenses=true").andExpect(status().isOk());
        assertThat(signals(activity, 3)).containsExactlyInAnyOrder("EVENT_CHANGED:" + eventId, "EXPENSE_CHANGED",
                "BALANCES_CHANGED");
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();
    }

    @Test
    void changesThatChangeNothingOrAreRefusedAreNotSignalled() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection ca = connect(a.token());
        BlockingQueue<Map<String, Object>> activity = subscribe(ca, "/topic/plans/" + planId + "/activity");
        awaitSubscribers("/topic/plans/" + planId + "/activity", 1);
        String eventId = JsonPath.read(postAs(a, "/api/v1/plans/" + planId + "/events", "{\"title\":\"Boat\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString(), "$.id");
        drain(activity, Duration.ofSeconds(1));   // "b joined", "Boat" added
        String event = "/api/v1/events/" + eventId;
        String me = event + "/attendees/me";

        postAs(a, me, null).andExpect(status().isNoContent());                       // everyone is going already
        putAs(a, event + "/attendees", "{\"everyone\":true}").andExpect(status().isOk());
        patchAs(a, event, "{\"title\":\"Boat\",\"attendeeIds\":null,\"version\":0}").andExpect(status().isOk());
        patchAs(a, event, "{\"title\":\"Refused\",\"attendeeIds\":[\"" + newUser().id() + "\"],\"version\":0}")
                .andExpect(status().isUnprocessableContent());
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();
        getAs(a, event).andExpect(jsonPath("$.title").value("Boat")).andExpect(jsonPath("$.version").value(0));

        deleteAs(a, me).andExpect(status().isNoContent());                           // now only b is going
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);
        deleteAs(a, me).andExpect(status().isNoContent());                           // not listed: nothing to do
        putAs(a, event + "/attendees", "{\"userIds\":[\"" + b.id() + "\"]}").andExpect(status().isOk());
        patchAs(a, event, "{\"attendeeIds\":[\"" + b.id() + "\"],\"version\":0}").andExpect(status().isOk());
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();
        postAs(a, me, null).andExpect(status().isNoContent());
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);
        postAs(a, me, null).andExpect(status().isNoContent());                       // listed already
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();

        String photo = JsonPath.read(postAs(a, event + "/photos", "{\"mediaId\":\"" + upload(a, "EVENT_PHOTO") + "\"}")
                .andExpect(status().isCreated()).andReturn().getResponse().getContentAsString(), "$.id");
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);
        deleteAs(a, event + "/photos/" + photo).andExpect(status().isNoContent());
        assertThat(signals(activity, 1)).containsExactly("EVENT_CHANGED:" + eventId);

        // Moved to plan level with the deleted event: the expense list changed, balances did not.
        postExpense(a, planId, linkedExpenseJson(a, "Fuel", eventId));
        signals(activity, 2);
        deleteAs(a, event + "?deleteExpenses=false").andExpect(status().isOk());
        assertThat(signals(activity, 2)).containsExactlyInAnyOrder("EVENT_CHANGED:" + eventId, "EXPENSE_CHANGED");
        assertThat(activity.poll(1, TimeUnit.SECONDS)).isNull();
    }

    @Test
    void aRemovedMemberStopsReceivingThePlan() throws Exception {
        TestUser a = newUser();
        TestUser b = newUser();
        UUID planId = createPlan(a);
        join(a, planId, b);
        Connection cb = connect(b.token());
        BlockingQueue<Map<String, Object>> errors = subscribe(cb, "/user/queue/errors");
        BlockingQueue<Map<String, Object>> toB = subscribe(cb, "/topic/plans/" + planId + "/messages");
        subscribe(cb, "/topic/plans/" + planId + "/activity");
        awaitSubscribers("/topic/plans/" + planId + "/messages", 1);
        awaitSubscribers("/topic/plans/" + planId + "/activity", 1);

        deleteAs(a, "/api/v1/plans/" + planId + "/members/" + b.id()).andExpect(status().isNoContent());

        Map<String, Object> notice = next(errors);
        assertThat(notice).containsEntry("code", "NOT_PLAN_MEMBER");
        assertThat(((Map<?, ?>) notice.get("details")).get("planId")).isEqualTo(planId.toString());
        awaitSubscribers("/topic/plans/" + planId + "/messages", 0);
        awaitSubscribers("/topic/plans/" + planId + "/activity", 0);
        drain(toB, Duration.ofMillis(500));   // a "… joined" message may have arrived before the removal

        postAs(a, "/api/v1/plans/" + planId + "/messages", """
                {"clientMsgId":"%s","type":"TEXT","body":"after removal"}""".formatted(UUID.randomUUID()))
                .andExpect(status().isCreated());
        assertThat(toB.poll(1, TimeUnit.SECONDS)).isNull();
        assertThat(cb.session().isConnected()).isTrue();   // other plans keep working
    }

    @Test
    void sessionsEndWhenTheTokenExpires() throws Exception {
        TestUser a = newUser();
        UUID planId = createPlan(a);
        Instant expiry = Instant.now().plusSeconds(2);
        Connection swept = connect(token(a.id(), expiry));
        Connection sending = connect(token(a.id(), expiry));
        await().atMost(Duration.ofSeconds(5)).until(() -> Instant.now().isAfter(expiry.plusMillis(200)));

        sending.session().send("/app/plans/" + planId + "/typing", Map.of());
        assertThat(sending.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("TOKEN_EXPIRED");

        sweeper.closeExpired();
        assertThat(swept.errors().poll(WAIT_SECONDS, TimeUnit.SECONDS)).isEqualTo("TOKEN_EXPIRED");
        await().atMost(Duration.ofSeconds(5)).until(() -> !swept.session().isConnected());
    }

    // --- helpers ---------------------------------------------------------------------------------------------

    /** A plain WebSocket speaking STOMP by hand, to send frames a STOMP client library never would. */
    private record RawSocket(WebSocketSession session, BlockingQueue<String> frames) {

        void send(String frame) throws Exception {
            session.sendMessage(new TextMessage(frame + "\0"));
        }

        String nextFrame() throws InterruptedException {
            while (true) {
                String frame = frames.poll(WAIT_SECONDS, TimeUnit.SECONDS);
                assertThat(frame).as("expected a STOMP frame").isNotNull();
                if (!frame.isBlank()) {
                    return frame;   // skip heartbeats
                }
            }
        }
    }

    private RawSocket raw() throws Exception {
        BlockingQueue<String> frames = new LinkedBlockingQueue<>();
        WebSocketSession session = new StandardWebSocketClient().execute(new TextWebSocketHandler() {
            @Override
            protected void handleTextMessage(WebSocketSession ws, TextMessage message) {
                frames.add(message.getPayload());
            }
        }, "ws://localhost:" + port + "/ws").get(WAIT_SECONDS, TimeUnit.SECONDS);
        rawSockets.add(session);
        return new RawSocket(session, frames);
    }

    private static String connectFrame(String token) {
        return "CONNECT\naccept-version:1.2\nhost:localhost\nheart-beat:0,0\nAuthorization:Bearer " + token + "\n\n";
    }

    private String createExpenseJson(TestUser payer, UUID planId) throws Exception {
        return postExpense(payer, planId, """
                {"title":"Taxi","paidBy":"%s","original":{"amountMinor":1000,"currency":"EUR"},
                 "splitType":"EQUAL","participants":[{"userId":"%s"}]}""".formatted(payer.id(), payer.id()));
    }

    private String postExpense(TestUser payer, UUID planId, String json) throws Exception {
        return mvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders
                        .post("/api/v1/plans/" + planId + "/expenses")
                        .header("Authorization", "Bearer " + payer.token())
                        .header("Idempotency-Key", UUID.randomUUID().toString())
                        .contentType(org.springframework.http.MediaType.APPLICATION_JSON)
                        .content(json))
                .andExpect(status().isCreated())
                .andReturn().getResponse().getContentAsString();
    }

    private static String expenseJson(TestUser payer, String title, long amountMinor, long version) {
        return """
                {"title":"%s","paidBy":"%s","original":{"amountMinor":%d,"currency":"EUR"},
                 "splitType":"EQUAL","participants":[{"userId":"%s"}],"version":%d}"""
                .formatted(title, payer.id(), amountMinor, payer.id(), version);
    }

    private static String linkedExpenseJson(TestUser payer, String title, String eventId) {
        return expenseJson(payer, title, 800, 0).replace("\"version\":0", "\"eventId\":\"" + eventId + "\"");
    }

    /** The next {@code n} activity signals as {@code TYPE:entityId} (or just {@code TYPE} without an entity). */
    private static List<String> signals(BlockingQueue<Map<String, Object>> queue, int n) throws InterruptedException {
        List<String> signals = new ArrayList<>();
        for (int i = 0; i < n; i++) {
            Map<String, Object> signal = next(queue);
            Object entityId = signal.get("entityId");
            signals.add(signal.get("type") + (entityId == null ? "" : ":" + entityId));
        }
        return signals;
    }

    private Connection connect(String token) throws Exception {
        return open(token);   // waits for CONNECTED
    }

    /** CONNECT that the server refuses: returns the ERROR frame's message. */
    private String connectRefused(String token) throws Exception {
        BlockingQueue<String> errors = new LinkedBlockingQueue<>();
        client().connectAsync("ws://localhost:" + port + "/ws", new WebSocketHttpHeaders(), connectHeaders(token),
                handler(errors));
        return errors.poll(WAIT_SECONDS, TimeUnit.SECONDS);
    }

    private Connection open(String token) throws Exception {
        BlockingQueue<String> errors = new LinkedBlockingQueue<>();
        StompSession session = client().connectAsync("ws://localhost:" + port + "/ws", new WebSocketHttpHeaders(),
                connectHeaders(token), handler(errors)).get(WAIT_SECONDS, TimeUnit.SECONDS);
        sessions.add(session);
        return new Connection(session, errors);
    }

    private static WebSocketStompClient client() {
        WebSocketStompClient client = new WebSocketStompClient(new StandardWebSocketClient());
        client.setMessageConverter(new CompositeMessageConverter(
                List.of(new ByteArrayMessageConverter(), new JacksonJsonMessageConverter())));
        return client;
    }

    private static StompHeaders connectHeaders(String token) {
        StompHeaders headers = new StompHeaders();
        if (token != null) {
            headers.add("Authorization", "Bearer " + token);
        }
        return headers;
    }

    private static StompSessionHandlerAdapter handler(BlockingQueue<String> errors) {
        return new StompSessionHandlerAdapter() {
            @Override
            public Type getPayloadType(StompHeaders headers) {
                return byte[].class;
            }

            @Override
            public void handleFrame(StompHeaders headers, Object payload) {
                errors.add(String.valueOf(headers.getFirst("message")));   // only ERROR frames reach the session handler
            }
        };
    }

    @SuppressWarnings("unchecked")
    private static BlockingQueue<Map<String, Object>> subscribe(Connection connection, String destination) {
        BlockingQueue<Map<String, Object>> received = new LinkedBlockingQueue<>();
        connection.session().subscribe(destination, new StompFrameHandler() {
            @Override
            public Type getPayloadType(StompHeaders headers) {
                return Map.class;
            }

            @Override
            public void handleFrame(StompHeaders headers, Object payload) {
                received.add((Map<String, Object>) payload);
            }
        });
        return received;
    }

    private void awaitSubscribers(String destination, int count) {
        SimpMessageHeaderAccessor headers = SimpMessageHeaderAccessor.create(SimpMessageType.MESSAGE);
        headers.setDestination(destination);
        var probe = MessageBuilder.createMessage(new byte[0], headers.getMessageHeaders());
        await().atMost(Duration.ofSeconds(WAIT_SECONDS)).until(() -> broker.getSubscriptionRegistry()
                .findSubscriptions(probe).values().stream().mapToInt(List::size).sum() == count);
    }

    private static Map<String, Object> next(BlockingQueue<Map<String, Object>> queue) throws InterruptedException {
        Map<String, Object> item = queue.poll(WAIT_SECONDS, TimeUnit.SECONDS);
        assertThat(item).as("expected a STOMP message within %ss", WAIT_SECONDS).isNotNull();
        return item;
    }

    /** The next TEXT/IMAGE message; SYSTEM messages (e.g. an asynchronous "… joined") are skipped. */
    private static Map<String, Object> nextMemberMessage(BlockingQueue<Map<String, Object>> queue)
            throws InterruptedException {
        while (true) {
            Map<String, Object> message = next(queue);
            if (!"SYSTEM".equals(message.get("type"))) {
                return message;
            }
        }
    }

    private static void drain(BlockingQueue<?> queue, Duration quiet) throws InterruptedException {
        while (queue.poll(quiet.toMillis(), TimeUnit.MILLISECONDS) != null) {
            // discard
        }
    }

    /** A token signed like AccessTokenService's, with a chosen expiry. */
    private String token(UUID userId, Instant expiresAt) {
        return Jwts.builder()
                .id(UUID.randomUUID().toString())
                .issuer("planplaytogether")
                .subject(userId.toString())
                .issuedAt(Date.from(expiresAt.minusSeconds(60)))
                .expiration(Date.from(expiresAt))
                .signWith(Keys.hmacShaKeyFor(jwtSecret.getBytes(StandardCharsets.UTF_8)), Jwts.SIG.HS256)
                .compact();
    }
}
