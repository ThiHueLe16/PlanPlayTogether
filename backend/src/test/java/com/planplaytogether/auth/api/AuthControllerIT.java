package com.planplaytogether.auth.api;

import static org.assertj.core.api.Assertions.assertThat;
import static org.hamcrest.Matchers.matchesPattern;
import static org.mockito.Mockito.atLeastOnce;
import static org.mockito.Mockito.verify;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.jayway.jsonpath.JsonPath;
import com.planplaytogether.TestcontainersConfiguration;
import com.planplaytogether.common.security.AccessTokenService;
import com.planplaytogether.common.security.JwtProperties;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import com.planplaytogether.common.security.TokenHasher;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.springframework.data.redis.core.StringRedisTemplate;
import java.util.regex.Matcher;
import java.util.regex.Pattern;
import org.junit.jupiter.api.Tag;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.webmvc.test.autoconfigure.AutoConfigureMockMvc;
import org.springframework.context.annotation.Import;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.mail.SimpleMailMessage;
import org.springframework.mail.javamail.JavaMailSender;
import org.springframework.test.context.ActiveProfiles;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

/**
 * Auth endpoints (contract §3) against real PostgreSQL and Redis. Outgoing mail is captured by a mock
 * {@link JavaMailSender}, which is how the test reads codes and magic links (SMS goes through mail in tests too).
 * Every test uses a fresh identifier, so the Redis send limit never leaks between tests.
 */
@Tag("integration")
@SpringBootTest
@AutoConfigureMockMvc
@ActiveProfiles("test")
@Import(TestcontainersConfiguration.class)
class AuthControllerIT {

    private static final Pattern CODE = Pattern.compile("code is (\\d{6})");
    private static final Pattern MAGIC_TOKEN = Pattern.compile("\\?token=([A-Za-z0-9_-]+)");

    @Autowired
    private MockMvc mvc;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private JwtProperties jwtProperties;

    @Autowired
    private StringRedisTemplate redis;

    @Autowired
    private TokenHasher tokenHasher;

    @MockitoBean
    private JavaMailSender mailSender;

    // ---------------------------------------------------------------- sign-in with a code

    @Test
    void emailCodeSignInCreatesAccountOnceAndReturnsTokens() throws Exception {
        String email = uniqueEmail();

        String challengeId = requestOtp("EMAIL", "  " + email.toUpperCase() + " ");
        SimpleMailMessage mail = lastMailTo(email);
        assertThat(mail.getText()).contains("?token=");

        String first = verifyCode(challengeId, codeFrom(mail))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").isString())
                .andExpect(jsonPath("$.refreshToken").isString())
                .andExpect(jsonPath("$.expiresIn").value(900))
                .andExpect(jsonPath("$.isNewUser").value(true))
                .andExpect(jsonPath("$.user.email").value(email))
                .andExpect(jsonPath("$.user.profileComplete").value(false))
                .andExpect(jsonPath("$.user.handle").doesNotExist())   // absent optional fields are omitted
                .andReturn().getResponse().getContentAsString();
        String userId = JsonPath.read(first, "$.user.id");

        String secondChallenge = requestOtp("EMAIL", email);
        verifyCode(secondChallenge, codeFrom(lastMailTo(email)))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isNewUser").value(false))
                .andExpect(jsonPath("$.user.id").value(userId));

        assertThat(jdbc.queryForObject("SELECT count(*) FROM users WHERE email = ?::citext", Long.class, email))
                .isEqualTo(1);
    }

    @Test
    void storesOnlyHashesOfCodesAndTokens() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        SimpleMailMessage mail = lastMailTo(email);
        String code = codeFrom(mail);
        String magicToken = magicTokenFrom(mail);

        var row = jdbc.queryForMap("SELECT code_hash, magic_token_hash FROM otp_challenges WHERE id = ?::uuid",
                challengeId);
        assertThat((String) row.get("code_hash")).startsWith("$2").doesNotContain(code);
        assertThat((String) row.get("magic_token_hash")).hasSize(64).isNotEqualTo(magicToken);

        String refreshToken = JsonPath.read(verifyCode(challengeId, code).andReturn().getResponse()
                .getContentAsString(), "$.refreshToken");
        assertThat(jdbc.queryForObject("SELECT count(*) FROM refresh_tokens WHERE token_hash = ?", Long.class,
                refreshToken)).isZero();
    }

    @Test
    void smsCodeSignInUsesThePhoneNumber() throws Exception {
        String phone = "+4915" + String.valueOf(System.nanoTime()).substring(4, 13);
        String challengeId = requestOtp("SMS", phone.substring(0, 3) + " " + phone.substring(3));

        SimpleMailMessage sms = lastMailTo("sms-" + phone.substring(1) + "@sms.invalid");
        assertThat(sms.getText()).doesNotContain("token=");

        verifyCode(challengeId, codeFrom(sms))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isNewUser").value(true))
                .andExpect(jsonPath("$.user.phone").value(phone))
                .andExpect(jsonPath("$.user.email").doesNotExist());
    }

    @Test
    void wrongCodeCountsAttemptsUntilLockedOut() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        String code = codeFrom(lastMailTo(email));
        String wrong = code.equals("000000") ? "111111" : "000000";

        for (int remaining = 4; remaining >= 0; remaining--) {
            verifyCode(challengeId, wrong)
                    .andExpect(status().isBadRequest())
                    .andExpect(jsonPath("$.code").value("OTP_INVALID"))
                    .andExpect(jsonPath("$.details.remainingAttempts").value(remaining))
                    .andExpect(jsonPath("$.traceId").isString());
        }
        // Even the right code is refused once the 5 attempts are used up.
        verifyCode(challengeId, code)
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.code").value("OTP_TOO_MANY_ATTEMPTS"))
                .andExpect(header().exists("Retry-After"));
    }

    @Test
    void codeWorksOnlyOnce() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        String code = codeFrom(lastMailTo(email));

        verifyCode(challengeId, code).andExpect(status().isOk());
        verifyCode(challengeId, code)
                .andExpect(status().isGone())
                .andExpect(jsonPath("$.code").value("OTP_EXPIRED"));
    }

    @Test
    void expiredCodeIsGone() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        String code = codeFrom(lastMailTo(email));
        jdbc.update("UPDATE otp_challenges SET expires_at = now() - interval '1 second' WHERE id = ?::uuid",
                challengeId);

        verifyCode(challengeId, code)
                .andExpect(status().isGone())
                .andExpect(jsonPath("$.code").value("OTP_EXPIRED"));
    }

    @Test
    void unknownChallengeIsOtpInvalid() throws Exception {
        verifyCode(UUID.randomUUID().toString(), "123456")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("OTP_INVALID"));
    }

    @Test
    void fourthCodeRequestWithinTheWindowIsRateLimited() throws Exception {
        String email = uniqueEmail();
        requestOtp("EMAIL", email);
        requestOtp("EMAIL", email);
        requestOtp("EMAIL", email);

        mvc.perform(post("/api/v1/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                        .content(otpRequestJson("EMAIL", email)))
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(header().string("Retry-After", matchesPattern("[1-9]\\d*")));
    }

    @Test
    void invalidRequestsAreValidationFailed() throws Exception {
        mvc.perform(post("/api/v1/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                        .content(otpRequestJson("EMAIL", "not-an-email")))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.details.fieldErrors[0].field").value("identifier"));

        mvc.perform(post("/api/v1/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"channel\":\"PIGEON\",\"identifier\":\"anna@mail.com\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"));

        mvc.perform(post("/api/v1/auth/otp/verify").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"challengeId\":\"" + UUID.randomUUID() + "\",\"code\":\"12ab\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_FAILED"))
                .andExpect(jsonPath("$.details.fieldErrors[0].field").value("code"));
    }

    // ---------------------------------------------------------------- magic link

    @Test
    void magicLinkSignsInOnce() throws Exception {
        String email = uniqueEmail();
        requestOtp("EMAIL", email);
        String token = magicTokenFrom(lastMailTo(email));

        verifyMagicLink(token)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.user.email").value(email))
                .andExpect(jsonPath("$.isNewUser").value(true));
        verifyMagicLink(token)
                .andExpect(status().isGone())
                .andExpect(jsonPath("$.code").value("OTP_EXPIRED"));
        verifyMagicLink("unknown-token")
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("OTP_INVALID"));
    }

    @Test
    void magicLinkAndCodeShareOneChallenge() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        SimpleMailMessage mail = lastMailTo(email);

        verifyMagicLink(magicTokenFrom(mail)).andExpect(status().isOk());
        verifyCode(challengeId, codeFrom(mail))
                .andExpect(status().isGone())
                .andExpect(jsonPath("$.code").value("OTP_EXPIRED"));
    }

    // ---------------------------------------------------------------- refresh, reuse detection, logout

    @Test
    void refreshRotatesAndReuseRevokesTheWholeSession() throws Exception {
        String original = signIn(uniqueEmail()).refreshToken();

        String rotated = JsonPath.read(refresh(original)
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.isNewUser").value(false))
                .andReturn().getResponse().getContentAsString(), "$.refreshToken");
        assertThat(rotated).isNotEqualTo(original);

        // Replaying the old token = theft signal: it fails AND the rotated token dies with it.
        refresh(original)
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
        refresh(rotated)
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
    }

    @Test
    void sessionsOnDifferentDevicesAreIndependent() throws Exception {
        String email = uniqueEmail();
        Session phone = signIn(email);
        Session tablet = signIn(email);

        logout(phone.refreshToken()).andExpect(status().isNoContent());

        refresh(phone.refreshToken()).andExpect(status().isUnauthorized());
        refresh(tablet.refreshToken()).andExpect(status().isOk());
    }

    @Test
    void logoutIsIdempotent() throws Exception {
        String refreshToken = signIn(uniqueEmail()).refreshToken();
        logout(refreshToken).andExpect(status().isNoContent());
        logout(refreshToken).andExpect(status().isNoContent());
        logout("never-issued").andExpect(status().isNoContent());
    }

    @Test
    void expiredRefreshTokenIsUnauthenticated() throws Exception {
        String email = uniqueEmail();
        String refreshToken = signIn(email).refreshToken();
        jdbc.update("UPDATE refresh_tokens SET expires_at = now() - interval '1 second' "
                + "WHERE user_id = (SELECT id FROM users WHERE email = ?::citext)", email);
        refresh(refreshToken)
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
    }

    // ---------------------------------------------------------------- bearer authentication

    @Test
    void accessTokenAuthenticatesProtectedEndpoints() throws Exception {
        String email = uniqueEmail();
        Session session = signIn(email);

        mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer " + session.accessToken()))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.email").value(email))
                .andExpect(jsonPath("$.profileComplete").value(false));
    }

    @Test
    void missingOrInvalidTokenIsUnauthenticatedEnvelope() throws Exception {
        mvc.perform(get("/api/v1/users/me"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"))
                .andExpect(jsonPath("$.message").isString())
                .andExpect(jsonPath("$.traceId").isString())
                .andExpect(header().exists("X-Trace-Id"));

        mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer not-a-jwt"))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("UNAUTHENTICATED"));
    }

    @Test
    void expiredAccessTokenIsTokenExpired() throws Exception {
        Session session = signIn(uniqueEmail());
        String userId = JsonPath.read(mvc.perform(get("/api/v1/users/me")
                        .header("Authorization", "Bearer " + session.accessToken()))
                .andReturn().getResponse().getContentAsString(), "$.id");
        Clock anHourAgo = Clock.fixed(Instant.now().minus(Duration.ofHours(1)), ZoneOffset.UTC);
        String expired = new AccessTokenService(jwtProperties, anHourAgo).issue(UUID.fromString(userId)).token();

        mvc.perform(get("/api/v1/users/me").header("Authorization", "Bearer " + expired))
                .andExpect(status().isUnauthorized())
                .andExpect(jsonPath("$.code").value("TOKEN_EXPIRED"));
    }

    @Test
    void unknownRouteUsesTheEnvelope() throws Exception {
        Session session = signIn(uniqueEmail());
        mvc.perform(get("/api/v1/does-not-exist").header("Authorization", "Bearer " + session.accessToken()))
                .andExpect(status().isNotFound())
                .andExpect(jsonPath("$.code").value("NOT_FOUND"));
    }

    // ---------------------------------------------------------------- brute-force protection

    @Test
    void newCodeRequestClosesThePreviousChallenge() throws Exception {
        String email = uniqueEmail();
        String first = requestOtp("EMAIL", email);
        SimpleMailMessage firstMail = lastMailTo(email);
        requestOtp("EMAIL", email);

        verifyCode(first, codeFrom(firstMail))
                .andExpect(status().isGone())
                .andExpect(jsonPath("$.code").value("OTP_EXPIRED"));
        verifyMagicLink(magicTokenFrom(firstMail)).andExpect(status().isGone());
    }

    @Test
    void wrongCodesAcrossChallengesLockCodeSignInButNotTheMagicLink() throws Exception {
        String email = uniqueEmail();
        for (int challenge = 0; challenge < 2; challenge++) {
            String challengeId = requestOtp("EMAIL", email);
            String wrong = wrongCodeFor(codeFrom(lastMailTo(email)));
            for (int attempt = 0; attempt < 5; attempt++) {
                verifyCode(challengeId, wrong).andExpect(status().isBadRequest());
            }
        }
        String challengeId = requestOtp("EMAIL", email);
        SimpleMailMessage mail = lastMailTo(email);

        verifyCode(challengeId, codeFrom(mail))
                .andExpect(status().isTooManyRequests())
                .andExpect(jsonPath("$.code").value("OTP_TOO_MANY_ATTEMPTS"))
                .andExpect(header().string("Retry-After", matchesPattern("[1-9]\\d*")));
        verifyMagicLink(magicTokenFrom(mail)).andExpect(status().isOk());
    }

    @Test
    void sendCounterWithoutTtlGetsItsTtlBack() throws Exception {
        String email = uniqueEmail();
        String key = "ppt:otp-sends:" + tokenHasher.sha256Hex("EMAIL:" + email);
        redis.opsForValue().set(key, "1");   // simulates a key that lost its expiry

        requestOtp("EMAIL", email);

        assertThat(redis.getExpire(key)).isPositive();
        assertThat(redis.opsForValue().get(key)).isEqualTo("2");
    }

    // ---------------------------------------------------------------- concurrency

    @Test
    void parallelWrongGuessesNeverExceedTheAttemptLimit() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        String wrong = wrongCodeFor(codeFrom(lastMailTo(email)));

        List<Integer> statuses = inParallel(8, () ->
                verifyCode(challengeId, wrong).andReturn().getResponse().getStatus());

        assertThat(statuses).filteredOn(s -> s == 400).hasSize(5);
        assertThat(statuses).filteredOn(s -> s == 429).hasSize(3);
    }

    @Test
    void parallelCodeAndMagicLinkSignInExactlyOnce() throws Exception {
        String email = uniqueEmail();
        String challengeId = requestOtp("EMAIL", email);
        SimpleMailMessage mail = lastMailTo(email);
        String code = codeFrom(mail);
        String token = magicTokenFrom(mail);

        List<Integer> statuses = inParallel(6, index -> (index % 2 == 0
                ? verifyCode(challengeId, code)
                : verifyMagicLink(token)).andReturn().getResponse().getStatus());

        assertThat(statuses).filteredOn(s -> s == 200).hasSize(1);
        assertThat(statuses).filteredOn(s -> s != 200).allMatch(s -> s == 410);
    }

    @Test
    void parallelRefreshWithOneTokenEndsTheSession() throws Exception {
        String refreshToken = signIn(uniqueEmail()).refreshToken();

        List<String> bodies = inParallel(2, () -> refresh(refreshToken).andReturn().getResponse()
                .getContentAsString());

        List<String> rotated = bodies.stream().filter(body -> body.contains("refreshToken"))
                .map(body -> (String) JsonPath.read(body, "$.refreshToken")).toList();
        assertThat(rotated).hasSize(1);
        // The loser presented an already-rotated token: reuse detection ended the whole session.
        refresh(rotated.getFirst()).andExpect(status().isUnauthorized());
    }

    // ---------------------------------------------------------------- helpers

    @FunctionalInterface
    private interface IndexedCall<T> {
        T call(int index) throws Exception;
    }

    private static <T> List<T> inParallel(int threads, java.util.concurrent.Callable<T> call) throws Exception {
        return inParallel(threads, index -> call.call());
    }

    private static <T> List<T> inParallel(int threads, IndexedCall<T> call) throws Exception {
        CountDownLatch start = new CountDownLatch(1);
        try (ExecutorService pool = Executors.newFixedThreadPool(threads)) {
            List<Future<T>> futures = new ArrayList<>();
            for (int i = 0; i < threads; i++) {
                int index = i;
                futures.add(pool.submit(() -> {
                    start.await();
                    return call.call(index);
                }));
            }
            start.countDown();
            List<T> results = new ArrayList<>();
            for (Future<T> future : futures) {
                results.add(future.get(30, TimeUnit.SECONDS));
            }
            return results;
        }
    }

    private static String wrongCodeFor(String code) {
        return code.equals("000000") ? "111111" : "000000";
    }

    private record Session(String accessToken, String refreshToken) {
    }

    private static String uniqueEmail() {
        return "user-" + UUID.randomUUID() + "@example.com";
    }

    private static String otpRequestJson(String channel, String identifier) {
        return "{\"channel\":\"" + channel + "\",\"identifier\":\"" + identifier + "\"}";
    }

    private String requestOtp(String channel, String identifier) throws Exception {
        String body = mvc.perform(post("/api/v1/auth/otp/request").contentType(MediaType.APPLICATION_JSON)
                        .content(otpRequestJson(channel, identifier)))
                .andExpect(status().isAccepted())
                .andExpect(jsonPath("$.expiresAt").isString())
                .andReturn().getResponse().getContentAsString();
        return JsonPath.read(body, "$.challengeId");
    }

    private ResultActions verifyCode(String challengeId, String code) throws Exception {
        return mvc.perform(post("/api/v1/auth/otp/verify").contentType(MediaType.APPLICATION_JSON)
                .content("{\"challengeId\":\"" + challengeId + "\",\"code\":\"" + code + "\"}"));
    }

    private ResultActions verifyMagicLink(String token) throws Exception {
        return mvc.perform(post("/api/v1/auth/magic-link/verify").contentType(MediaType.APPLICATION_JSON)
                .content("{\"token\":\"" + token + "\"}"));
    }

    private ResultActions refresh(String refreshToken) throws Exception {
        return mvc.perform(post("/api/v1/auth/refresh").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}"));
    }

    private ResultActions logout(String refreshToken) throws Exception {
        return mvc.perform(post("/api/v1/auth/logout").contentType(MediaType.APPLICATION_JSON)
                .content("{\"refreshToken\":\"" + refreshToken + "\"}"));
    }

    private Session signIn(String email) throws Exception {
        String challengeId = requestOtp("EMAIL", email);
        String body = verifyCode(challengeId, codeFrom(lastMailTo(email)))
                .andExpect(status().isOk())
                .andReturn().getResponse().getContentAsString();
        return new Session(JsonPath.read(body, "$.accessToken"), JsonPath.read(body, "$.refreshToken"));
    }

    private SimpleMailMessage lastMailTo(String recipient) {
        ArgumentCaptor<SimpleMailMessage> captor = ArgumentCaptor.forClass(SimpleMailMessage.class);
        verify(mailSender, atLeastOnce()).send(captor.capture());
        List<SimpleMailMessage> toRecipient = captor.getAllValues().stream()
                .filter(message -> message.getTo() != null && List.of(message.getTo()).contains(recipient))
                .toList();
        assertThat(toRecipient).as("mail to %s", recipient).isNotEmpty();
        return toRecipient.getLast();
    }

    private static String codeFrom(SimpleMailMessage message) {
        return group(CODE, message.getText());
    }

    private static String magicTokenFrom(SimpleMailMessage message) {
        return group(MAGIC_TOKEN, message.getText());
    }

    private static String group(Pattern pattern, String text) {
        Matcher matcher = pattern.matcher(text);
        assertThat(matcher.find()).as("pattern %s in mail", pattern).isTrue();
        return matcher.group(1);
    }
}
