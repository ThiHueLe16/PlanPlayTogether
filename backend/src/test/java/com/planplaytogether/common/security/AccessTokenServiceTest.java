package com.planplaytogether.common.security;

import static com.planplaytogether.common.error.DomainAssertions.assertDomainError;
import static org.assertj.core.api.Assertions.assertThat;

import com.planplaytogether.common.error.ErrorCode;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.Test;

class AccessTokenServiceTest {

    private static final String SECRET = "unit-test-secret-that-is-at-least-32-bytes";
    private static final Instant NOW = Instant.parse("2026-12-13T10:00:00Z");
    private static final UUID USER = UUID.fromString("0193b0c4-1d2e-7000-8000-000000000001");

    private static AccessTokenService serviceAt(Instant now, String secret) {
        return new AccessTokenService(new JwtProperties(secret, Duration.ofMinutes(15), Duration.ofDays(30)),
                Clock.fixed(now, ZoneOffset.UTC));
    }

    @Test
    void issuedTokenVerifiesToTheUser() {
        AccessTokenService service = serviceAt(NOW, SECRET);
        IssuedAccessToken issued = service.issue(USER);

        assertThat(issued.expiresInSeconds()).isEqualTo(900);
        assertThat(service.verify(issued.token())).isEqualTo(USER);
    }

    @Test
    void tokenIsStillValidJustBeforeExpiry() {
        String token = serviceAt(NOW, SECRET).issue(USER).token();
        assertThat(serviceAt(NOW.plusSeconds(899), SECRET).verify(token)).isEqualTo(USER);
    }

    @Test
    void expiredTokenIsTokenExpired() {
        String token = serviceAt(NOW, SECRET).issue(USER).token();
        assertDomainError(() -> serviceAt(NOW.plus(Duration.ofMinutes(16)), SECRET).verify(token),
                ErrorCode.TOKEN_EXPIRED);
    }

    @Test
    void tamperedTokenIsUnauthenticated() {
        String token = serviceAt(NOW, SECRET).issue(USER).token();
        String tampered = token.substring(0, token.length() - 2) + (token.endsWith("AA") ? "BB" : "AA");
        assertDomainError(() -> serviceAt(NOW, SECRET).verify(tampered), ErrorCode.UNAUTHENTICATED);
    }

    @Test
    void tokenSignedWithAnotherSecretIsUnauthenticated() {
        String token = serviceAt(NOW, "another-secret-that-is-also-32-bytes-long!").issue(USER).token();
        assertDomainError(() -> serviceAt(NOW, SECRET).verify(token), ErrorCode.UNAUTHENTICATED);
    }

    @Test
    void garbageIsUnauthenticated() {
        AccessTokenService service = serviceAt(NOW, SECRET);
        assertDomainError(() -> service.verify("not-a-jwt"), ErrorCode.UNAUTHENTICATED);
        assertDomainError(() -> service.verify(""), ErrorCode.UNAUTHENTICATED);
    }

    @Test
    void unsignedTokenIsRejected() {
        String header = java.util.Base64.getUrlEncoder().withoutPadding().encodeToString("{\"alg\":\"none\"}".getBytes());
        String payload = java.util.Base64.getUrlEncoder().withoutPadding().encodeToString(
                ("{\"iss\":\"planplaytogether\",\"sub\":\"" + USER + "\",\"exp\":4102444800}").getBytes());
        assertDomainError(() -> serviceAt(NOW, SECRET).verify(header + "." + payload + "."), ErrorCode.UNAUTHENTICATED);
    }
}
