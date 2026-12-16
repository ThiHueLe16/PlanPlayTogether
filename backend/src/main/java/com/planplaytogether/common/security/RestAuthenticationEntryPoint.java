package com.planplaytogether.common.security;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.security.core.AuthenticationException;
import org.springframework.security.web.AuthenticationEntryPoint;
import org.springframework.stereotype.Component;
import org.springframework.web.servlet.HandlerExceptionResolver;

/**
 * 401 for unauthenticated calls to protected endpoints. Hands a {@link DomainException} to MVC's exception
 * resolver so the response is the same error envelope the controllers produce.
 */
@Component
public class RestAuthenticationEntryPoint implements AuthenticationEntryPoint {

    private final HandlerExceptionResolver resolver;

    public RestAuthenticationEntryPoint(@Qualifier("handlerExceptionResolver") HandlerExceptionResolver resolver) {
        this.resolver = resolver;
    }

    @Override
    public void commence(HttpServletRequest request, HttpServletResponse response,
            AuthenticationException authException) {
        DomainException error = request.getAttribute(JwtAuthenticationFilter.AUTH_ERROR_ATTRIBUTE) == ErrorCode.TOKEN_EXPIRED
                ? new DomainException(ErrorCode.TOKEN_EXPIRED, "Your session token expired. Refresh it and retry.")
                : new DomainException(ErrorCode.UNAUTHENTICATED, "Sign in to continue.");
        resolver.resolveException(request, response, null, error);
    }
}
