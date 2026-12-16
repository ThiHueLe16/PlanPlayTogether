package com.planplaytogether.common.security;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.http.HttpMethod;
import org.springframework.security.config.annotation.web.builders.HttpSecurity;
import org.springframework.security.config.annotation.web.configurers.AbstractHttpConfigurer;
import org.springframework.security.config.http.SessionCreationPolicy;
import org.springframework.security.web.SecurityFilterChain;
import org.springframework.security.web.authentication.UsernamePasswordAuthenticationFilter;

/**
 * Stateless bearer-token security: no sessions, cookies, CSRF, form or basic login. Public: the auth endpoints
 * (contract §3) and health; API docs only when {@code springdoc.api-docs.enabled} is true (dev/test profiles), so
 * turning the docs on elsewhere still keeps them behind authentication. Everything else needs a valid access
 * token. Plan-scoped membership checks happen per endpoint through {@code PlanAccessGuard}, not here.
 */
@Configuration(proxyBeanMethods = false)
public class SecurityConfiguration {

    @Bean
    SecurityFilterChain apiSecurityFilterChain(HttpSecurity http, AccessTokenService accessTokens,
            RestAuthenticationEntryPoint entryPoint, RestAccessDeniedHandler accessDeniedHandler,
            @Value("${springdoc.api-docs.enabled:false}") boolean apiDocsPublic) {
        return http
                .csrf(AbstractHttpConfigurer::disable)
                .httpBasic(AbstractHttpConfigurer::disable)
                .formLogin(AbstractHttpConfigurer::disable)
                .logout(AbstractHttpConfigurer::disable)
                .requestCache(AbstractHttpConfigurer::disable)
                .sessionManagement(session -> session.sessionCreationPolicy(SessionCreationPolicy.STATELESS))
                .authorizeHttpRequests(auth -> {
                    auth.requestMatchers(HttpMethod.POST, "/api/v1/auth/**").permitAll();
                    auth.requestMatchers("/actuator/health/**", "/error").permitAll();
                    // STOMP handshake: the client authenticates in the CONNECT frame (chat StompAuthInterceptor).
                    auth.requestMatchers("/ws").permitAll();
                    if (apiDocsPublic) {
                        auth.requestMatchers("/v3/api-docs/**", "/swagger-ui/**", "/swagger-ui.html").permitAll();
                    }
                    auth.anyRequest().authenticated();
                })
                .exceptionHandling(errors -> errors
                        .authenticationEntryPoint(entryPoint)
                        .accessDeniedHandler(accessDeniedHandler))
                .addFilterBefore(new JwtAuthenticationFilter(accessTokens), UsernamePasswordAuthenticationFilter.class)
                .build();
    }
}
