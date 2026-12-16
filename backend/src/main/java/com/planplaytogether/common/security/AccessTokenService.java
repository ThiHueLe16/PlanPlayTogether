package com.planplaytogether.common.security;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.ExpiredJwtException;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.JwtParser;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;
import javax.crypto.SecretKey;
import org.springframework.stereotype.Service;

/**
 * Signs and verifies access tokens: HS256 JWTs with {@code sub} = user id, issuer {@value #ISSUER}, lifetime
 * {@code ppt.jwt.access-token-ttl}. Verification failures become {@code TOKEN_EXPIRED} (client should refresh) or
 * {@code UNAUTHENTICATED}. Tokens are never logged.
 */
@Service
public class AccessTokenService {

    static final String ISSUER = "planplaytogether";

    private final SecretKey key;
    private final JwtProperties properties;
    private final Clock clock;
    private final JwtParser parser;

    public AccessTokenService(JwtProperties properties, Clock clock) {
        this.properties = properties;
        this.clock = clock;
        this.key = Keys.hmacShaKeyFor(properties.secret().getBytes(StandardCharsets.UTF_8));   // < 32 bytes → fails fast
        this.parser = Jwts.parser()
                .verifyWith(key)
                .requireIssuer(ISSUER)
                .clock(() -> Date.from(clock.instant()))
                .build();
    }

    public IssuedAccessToken issue(UUID userId) {
        Instant now = clock.instant();
        String token = Jwts.builder()
                .id(UuidV7.generate().toString())
                .issuer(ISSUER)
                .subject(userId.toString())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(properties.accessTokenTtl())))
                .signWith(key, Jwts.SIG.HS256)
                .compact();
        return new IssuedAccessToken(token, properties.accessTokenTtl().toSeconds());
    }

    /** Returns the user id of a valid token; throws {@code TOKEN_EXPIRED} or {@code UNAUTHENTICATED} otherwise. */
    public UUID verify(String token) {
        return verifyWithExpiry(token).userId();
    }

    /** Like {@link #verify}, plus when the token expires (a STOMP session must end then). */
    public VerifiedAccessToken verifyWithExpiry(String token) {
        try {
            Claims claims = parser.parseSignedClaims(token).getPayload();
            return new VerifiedAccessToken(UUID.fromString(claims.getSubject()), claims.getExpiration().toInstant());
        } catch (ExpiredJwtException ex) {
            throw new DomainException(ErrorCode.TOKEN_EXPIRED, "Your session token expired. Refresh it and retry.");
        } catch (JwtException | IllegalArgumentException | NullPointerException ex) {
            throw new DomainException(ErrorCode.UNAUTHENTICATED, "Invalid access token.");
        }
    }
}
