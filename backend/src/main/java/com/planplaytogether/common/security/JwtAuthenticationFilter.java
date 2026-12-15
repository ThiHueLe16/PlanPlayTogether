package com.planplaytogether.common.security;

import com.planplaytogether.common.error.DomainException;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.util.List;
import java.util.UUID;
import org.springframework.http.HttpHeaders;
import org.springframework.security.authentication.UsernamePasswordAuthenticationToken;
import org.springframework.security.core.context.SecurityContext;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.web.filter.OncePerRequestFilter;

/**
 * Reads {@code Authorization: Bearer <accessToken>} and, when valid, authenticates the request as a
 * {@link CurrentUser}. An invalid or expired token leaves the request anonymous and records the reason in the
 * request attribute {@value #AUTH_ERROR_ATTRIBUTE}, so {@link RestAuthenticationEntryPoint} can answer
 * {@code TOKEN_EXPIRED} vs {@code UNAUTHENTICATED} if the endpoint needs authentication.
 * Not a Spring bean on purpose: it is added to the security chain only, never as a plain servlet filter.
 */
public class JwtAuthenticationFilter extends OncePerRequestFilter {

    public static final String AUTH_ERROR_ATTRIBUTE = "ppt.authError";

    private static final String BEARER_PREFIX = "Bearer ";

    private final AccessTokenService accessTokens;

    public JwtAuthenticationFilter(AccessTokenService accessTokens) {
        this.accessTokens = accessTokens;
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        String header = request.getHeader(HttpHeaders.AUTHORIZATION);
        if (header != null && header.regionMatches(true, 0, BEARER_PREFIX, 0, BEARER_PREFIX.length())) {
            try {
                UUID userId = accessTokens.verify(header.substring(BEARER_PREFIX.length()).strip());
                SecurityContext context = SecurityContextHolder.createEmptyContext();
                context.setAuthentication(
                        UsernamePasswordAuthenticationToken.authenticated(new CurrentUser(userId), null, List.of()));
                SecurityContextHolder.setContext(context);
            } catch (DomainException ex) {
                request.setAttribute(AUTH_ERROR_ATTRIBUTE, ex.code());
            }
        }
        chain.doFilter(request, response);
    }
}
