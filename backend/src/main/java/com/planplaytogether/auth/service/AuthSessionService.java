package com.planplaytogether.auth.service;

import com.planplaytogether.common.security.TokenHasher;
import com.planplaytogether.common.security.SecretGenerator;
import com.planplaytogether.auth.domain.OtpChannel;
import com.planplaytogether.auth.domain.RefreshToken;
import com.planplaytogether.auth.repository.RefreshTokenRepository;
import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.id.UuidV7;
import com.planplaytogether.common.security.AccessTokenService;
import com.planplaytogether.common.security.IssuedAccessToken;
import com.planplaytogether.common.security.JwtProperties;
import com.planplaytogether.user.ProvisionedUser;
import com.planplaytogether.user.UserAccounts;
import com.planplaytogether.user.UserProfile;
import java.time.Clock;
import java.time.Instant;
import java.util.UUID;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Issues, rotates and revokes sessions. A session is a refresh-token family: sign-in starts one, every refresh
 * replaces the presented token by a successor in the same family, logout revokes the family. Re-using a revoked
 * refresh token revokes the whole family (it was stolen or replayed) and answers {@code UNAUTHENTICATED}.
 */
@Service
public class AuthSessionService {

    private final UserAccounts users;
    private final AccessTokenService accessTokens;
    private final RefreshTokenRepository refreshTokens;
    private final SecretGenerator secrets;
    private final TokenHasher hasher;
    private final JwtProperties jwtProperties;
    private final Clock clock;

    public AuthSessionService(UserAccounts users, AccessTokenService accessTokens,
            RefreshTokenRepository refreshTokens, SecretGenerator secrets, TokenHasher hasher,
            JwtProperties jwtProperties, Clock clock) {
        this.users = users;
        this.accessTokens = accessTokens;
        this.refreshTokens = refreshTokens;
        this.secrets = secrets;
        this.hasher = hasher;
        this.jwtProperties = jwtProperties;
        this.clock = clock;
    }

    /** Signs in the owner of a verified identifier, creating the account on first sign-in. */
    @Transactional
    public AuthSession signIn(OtpChannel channel, String identifier) {
        ProvisionedUser provisioned = switch (channel) {
            case EMAIL -> users.provisionByEmail(identifier);
            case SMS -> users.provisionByPhone(identifier);
        };
        return issue(provisioned.profile(), provisioned.created(), UuidV7.generate());
    }

    /**
     * Rotates a refresh token. {@code noRollbackFor}: when reuse is detected, the family revocation must be committed
     * even though the call then fails.
     */
    @Transactional(noRollbackFor = DomainException.class)
    public AuthSession refresh(String rawRefreshToken) {
        Instant now = clock.instant();
        RefreshToken token = refreshTokens.findByTokenHashForUpdate(hasher.sha256Hex(rawRefreshToken))
                .orElseThrow(AuthSessionService::invalidRefreshToken);
        if (token.isRevoked()) {
            refreshTokens.revokeFamily(token.getFamilyId(), now);
            throw invalidRefreshToken();
        }
        if (token.isExpiredAt(now)) {
            throw invalidRefreshToken();
        }
        token.revoke(now);
        UserProfile user;
        try {
            user = users.profileOf(token.getUserId());
        } catch (DomainException userGone) {
            throw invalidRefreshToken();
        }
        return issue(user, false, token.getFamilyId());
    }

    /** Ends the session the refresh token belongs to. Unknown or already revoked tokens are ignored (idempotent). */
    @Transactional
    public void logout(String rawRefreshToken) {
        refreshTokens.findByTokenHash(hasher.sha256Hex(rawRefreshToken))
                .ifPresent(token -> refreshTokens.revokeFamily(token.getFamilyId(), clock.instant()));
    }

    private AuthSession issue(UserProfile user, boolean newUser, UUID familyId) {
        Instant now = clock.instant();
        String rawRefreshToken = secrets.urlSafeToken();
        refreshTokens.save(new RefreshToken(user.id(), hasher.sha256Hex(rawRefreshToken), familyId, now,
                now.plus(jwtProperties.refreshTokenTtl())));
        IssuedAccessToken access = accessTokens.issue(user.id());
        return new AuthSession(access.token(), rawRefreshToken, access.expiresInSeconds(), user, newUser);
    }

    private static DomainException invalidRefreshToken() {
        return new DomainException(ErrorCode.UNAUTHENTICATED, "Your session has ended. Please sign in again.");
    }
}
