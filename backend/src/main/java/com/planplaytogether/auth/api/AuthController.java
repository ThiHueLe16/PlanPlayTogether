package com.planplaytogether.auth.api;

import com.planplaytogether.auth.api.dto.AuthResponse;
import com.planplaytogether.auth.api.dto.OtpChallengeResponse;
import com.planplaytogether.auth.api.dto.RefreshTokenRequest;
import com.planplaytogether.auth.api.dto.RequestOtpRequest;
import com.planplaytogether.auth.api.dto.VerifyMagicLinkRequest;
import com.planplaytogether.auth.api.dto.VerifyOtpRequest;
import com.planplaytogether.auth.service.AuthSessionService;
import com.planplaytogether.auth.service.OtpChallengeService;
import com.planplaytogether.auth.service.OtpVerificationService;
import com.planplaytogether.common.web.ClientIpResolver;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** Public sign-in endpoints (contract §3). HTTP only; the rules live in the services. */
@RestController
@RequestMapping("/api/v1/auth")
public class AuthController {

    private final OtpChallengeService challenges;
    private final OtpVerificationService verification;
    private final AuthSessionService sessions;
    private final ClientIpResolver clientIps;

    public AuthController(OtpChallengeService challenges, OtpVerificationService verification,
            AuthSessionService sessions, ClientIpResolver clientIps) {
        this.challenges = challenges;
        this.verification = verification;
        this.sessions = sessions;
        this.clientIps = clientIps;
    }

    @PostMapping("/otp/request")
    @ResponseStatus(HttpStatus.ACCEPTED)
    public OtpChallengeResponse requestOtp(@Valid @RequestBody RequestOtpRequest request, HttpServletRequest http) {
        return OtpChallengeResponse.from(
                challenges.request(request.channel(), request.identifier(), clientIps.resolve(http)));
    }

    @PostMapping("/otp/verify")
    public AuthResponse verifyOtp(@Valid @RequestBody VerifyOtpRequest request) {
        return AuthResponse.from(verification.verifyCode(request.challengeId(), request.code()));
    }

    @PostMapping("/magic-link/verify")
    public AuthResponse verifyMagicLink(@Valid @RequestBody VerifyMagicLinkRequest request) {
        return AuthResponse.from(verification.verifyMagicLink(request.token()));
    }

    @PostMapping("/refresh")
    public AuthResponse refresh(@Valid @RequestBody RefreshTokenRequest request) {
        return AuthResponse.from(sessions.refresh(request.refreshToken()));
    }

    @PostMapping("/logout")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    public void logout(@Valid @RequestBody RefreshTokenRequest request) {
        sessions.logout(request.refreshToken());
    }
}
