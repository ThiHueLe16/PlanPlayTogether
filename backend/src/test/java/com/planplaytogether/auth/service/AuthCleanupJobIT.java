package com.planplaytogether.auth.service;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.planplaytogether.ApiTestSupport;
import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.http.MediaType;

/** {@link AuthCleanupJob}: only what can no longer sign anyone in is deleted. */
class AuthCleanupJobIT extends ApiTestSupport {

    @Autowired
    private AuthCleanupJob job;

    @Test
    void deletesLongExpiredChallengesAndDeadFamiliesOnly() {
        Instant now = Instant.now();
        UUID oldChallenge = challenge(now.minus(Duration.ofDays(2)));
        UUID recentlyExpired = challenge(now.minus(Duration.ofHours(1)));
        UUID open = challenge(now.plus(Duration.ofMinutes(5)));

        UUID user = newUser().id();
        UUID dead = UUID.randomUUID();
        UUID deadOld = token(user, dead, now.minus(Duration.ofDays(40)), true);
        UUID deadNewest = token(user, dead, now.minus(Duration.ofDays(8)), false);
        UUID live = UUID.randomUUID();
        UUID liveOld = token(user, live, now.minus(Duration.ofDays(40)), true);        // expired long ago: no use
        UUID liveRotated = token(user, live, now.plus(Duration.ofDays(5)), true);     // reuse detection: stays
        UUID liveNewest = token(user, live, now.plus(Duration.ofDays(20)), false);
        UUID loggedOut = UUID.randomUUID();   // logout revoked the family; its newest token has not expired yet
        UUID loggedOutNewest = token(user, loggedOut, now.plus(Duration.ofDays(10)), true);
        UUID recent = UUID.randomUUID();
        UUID recentlyExpiredToken = token(user, recent, now.minus(Duration.ofDays(1)), false);

        job.run();

        assertThat(exists("otp_challenges", oldChallenge)).isFalse();
        assertThat(exists("otp_challenges", recentlyExpired)).isTrue();
        assertThat(exists("otp_challenges", open)).isTrue();
        assertThat(exists("refresh_tokens", deadOld)).isFalse();
        assertThat(exists("refresh_tokens", deadNewest)).isFalse();
        assertThat(exists("refresh_tokens", liveOld)).isFalse();
        assertThat(exists("refresh_tokens", liveRotated)).isTrue();
        assertThat(exists("refresh_tokens", liveNewest)).isTrue();
        assertThat(exists("refresh_tokens", loggedOutNewest)).isTrue();
        assertThat(exists("refresh_tokens", recentlyExpiredToken)).isTrue();
    }

    @Test
    void aPurgedChallengeAnswersOtpInvalid() throws Exception {
        UUID purged = challenge(Instant.now().minus(Duration.ofDays(2)));
        mvc.perform(post("/api/v1/auth/otp/verify").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"challengeId\":\"" + purged + "\",\"code\":\"123456\"}"))
                .andExpect(status().isGone());   // still there: expired
        job.run();
        mvc.perform(post("/api/v1/auth/otp/verify").contentType(MediaType.APPLICATION_JSON)
                        .content("{\"challengeId\":\"" + purged + "\",\"code\":\"123456\"}"))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("OTP_INVALID"));
    }

    @Test
    void negativeRetentionIsRefused() {
        assertThatThrownBy(() -> new AuthCleanupProperties(Duration.ofDays(-1), Duration.ofDays(7)))
                .isInstanceOf(IllegalArgumentException.class);
    }

    private UUID challenge(Instant expiresAt) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO otp_challenges (id, channel, identifier, code_hash, expires_at) "
                + "VALUES (?, 'EMAIL', ?, 'x', ?)", id, "cleanup-" + id + "@example.com", Timestamp.from(expiresAt));
        return id;
    }

    private UUID token(UUID userId, UUID familyId, Instant expiresAt, boolean revoked) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO refresh_tokens (id, user_id, token_hash, family_id, expires_at, revoked_at) "
                + "VALUES (?, ?, ?, ?, ?, ?)", id, userId, "hash-" + id, familyId, Timestamp.from(expiresAt),
                revoked ? Timestamp.from(expiresAt.minus(Duration.ofDays(29))) : null);
        return id;
    }

    private boolean exists(String table, UUID id) {
        return jdbc.queryForObject("SELECT count(*) FROM " + table + " WHERE id = ?", Long.class, id) > 0;
    }
}
