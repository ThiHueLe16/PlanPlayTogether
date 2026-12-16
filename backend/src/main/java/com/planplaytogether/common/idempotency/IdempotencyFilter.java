package com.planplaytogether.common.idempotency;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.security.CurrentUser;
import jakarta.servlet.FilterChain;
import jakarta.servlet.ServletException;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.io.IOException;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.time.Clock;
import java.time.Duration;
import java.util.HexFormat;
import java.util.Optional;
import java.util.UUID;
import java.util.regex.Pattern;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.http.MediaType;
import org.springframework.security.core.Authentication;
import org.springframework.security.core.context.SecurityContextHolder;
import org.springframework.stereotype.Component;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;
import org.springframework.web.filter.OncePerRequestFilter;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.HandlerExceptionResolver;
import org.springframework.web.servlet.HandlerExecutionChain;
import org.springframework.web.servlet.mvc.method.annotation.RequestMappingHandlerMapping;
import org.springframework.web.util.ContentCachingResponseWrapper;

/**
 * {@code Idempotency-Key} for handlers marked {@link Idempotent} (contract §1). Runs after Spring Security (it needs
 * the caller). In ONE transaction: claim the key, run the handler (whose services join this transaction), and store
 * a 2xx answer — so the work and its stored answer commit together or not at all, and a crash can never leave a key
 * that blocks retries. Any non-2xx answer rolls everything back, key included: a retry runs again.
 * <ul>
 *   <li>same key + same request within 24 h → the stored answer, with header {@code Idempotent-Replayed: true};</li>
 *   <li>same key, other request (method + path + body) → {@code 422 IDEMPOTENCY_KEY_REUSED};</li>
 *   <li>same key while the first is still running → waits for it (≤ 3 s), else {@code 409 REQUEST_IN_PROGRESS};</li>
 *   <li>header missing or not 1–100 visible ASCII characters → {@code 400 VALIDATION_FAILED}.</li>
 * </ul>
 */
@Component
public class IdempotencyFilter extends OncePerRequestFilter {

    public static final String HEADER = "Idempotency-Key";
    static final Duration REPLAY_WINDOW = Duration.ofHours(24);
    private static final Pattern KEY = Pattern.compile("[\\x21-\\x7E]{1,100}");
    /** Idempotent bodies are small JSON documents; the body is buffered (for the hash), so it is capped. */
    static final int MAX_BODY_BYTES = 256 * 1024;

    private final RequestMappingHandlerMapping handlerMapping;
    private final IdempotencyKeyRepository keys;
    private final TransactionTemplate transaction;
    private final HandlerExceptionResolver resolver;
    private final Clock clock;

    public IdempotencyFilter(@Qualifier("requestMappingHandlerMapping") RequestMappingHandlerMapping handlerMapping,
            IdempotencyKeyRepository keys, PlatformTransactionManager transactionManager,
            @Qualifier("handlerExceptionResolver") HandlerExceptionResolver resolver, Clock clock) {
        this.handlerMapping = handlerMapping;
        this.keys = keys;
        this.transaction = new TransactionTemplate(transactionManager);
        this.resolver = resolver;
        this.clock = clock;
    }

    @Override
    protected boolean shouldNotFilter(HttpServletRequest request) {
        return !"POST".equals(request.getMethod());
    }

    @Override
    protected void doFilterInternal(HttpServletRequest request, HttpServletResponse response, FilterChain chain)
            throws ServletException, IOException {
        Optional<UUID> userId = currentUserId();
        if (userId.isEmpty() || !isIdempotentHandler(request)) {
            chain.doFilter(request, response);
            return;
        }
        String key = request.getHeader(HEADER);
        if (key == null || !KEY.matcher(key).matches()) {
            resolver.resolveException(request, response, null, DomainException.invalidField(HEADER,
                    "send a unique key (1–100 visible ASCII characters, e.g. a UUID) with this request"));
            return;
        }

        if (request.getContentLengthLong() > MAX_BODY_BYTES) {
            resolver.resolveException(request, response, null, tooLarge());
            return;
        }
        byte[] body = request.getInputStream().readNBytes(MAX_BODY_BYTES + 1);   // also bounds chunked bodies
        if (body.length > MAX_BODY_BYTES) {
            resolver.resolveException(request, response, null, tooLarge());
            return;
        }

        CachedBodyRequest cached = new CachedBodyRequest(request, body);
        ContentCachingResponseWrapper wrapped = new ContentCachingResponseWrapper(response);
        String hash = requestHash(cached);
        Optional<StoredResponse> replay;
        try {
            replay = transaction.execute(status -> {
                Optional<StoredResponse> stored = keys.claim(userId.get(), key, hash,
                        clock.instant().minus(REPLAY_WINDOW));
                if (stored.isPresent()) {
                    return stored;
                }
                run(chain, cached, wrapped);
                int code = wrapped.getStatus();
                if (code < 200 || code >= 300) {
                    status.setRollbackOnly();   // the handler's work (if any) and the key: a retry runs again
                    return Optional.<StoredResponse>empty();
                }
                try {
                    // The handler's services joined this transaction, so their pending writes are flushed here, after
                    // the controller returned: turn a failure into the error envelope instead of a container 500.
                    status.flush();
                    byte[] answer = wrapped.getContentAsByteArray();
                    keys.complete(userId.get(), key, code,
                            answer.length == 0 ? null : new String(answer, StandardCharsets.UTF_8));
                } catch (RuntimeException flushFailed) {
                    status.setRollbackOnly();
                    answerWithError(cached, wrapped, flushFailed);
                }
                return Optional.<StoredResponse>empty();
            });
        } catch (ChainFailure failure) {
            throw failure.unwrap();
        } catch (RuntimeException failed) {
            // A refused claim (key reused / in progress), or a failure at commit (e.g. a deferred constraint).
            answerWithError(cached, wrapped, failed);
            wrapped.copyBodyToResponse();
            return;
        }
        if (replay != null && replay.isPresent()) {
            response.setStatus(replay.get().status());
            response.setHeader("Idempotent-Replayed", "true");
            if (replay.get().body() != null) {
                response.setContentType(MediaType.APPLICATION_JSON_VALUE);
                response.setCharacterEncoding(StandardCharsets.UTF_8.name());
                response.getWriter().write(replay.get().body());
            }
            return;
        }
        wrapped.copyBodyToResponse();
    }

    private void answerWithError(HttpServletRequest request, ContentCachingResponseWrapper response,
            RuntimeException ex) {
        response.resetBuffer();
        resolver.resolveException(request, response, null, ex);
    }

    private static DomainException tooLarge() {
        return DomainException.invalidField("body", "must be at most " + MAX_BODY_BYTES / 1024 + " KB");
    }

    private static void run(FilterChain chain, HttpServletRequest request, HttpServletResponse response) {
        try {
            chain.doFilter(request, response);
        } catch (IOException | ServletException ex) {
            throw new ChainFailure(ex);
        }
    }

    private boolean isIdempotentHandler(HttpServletRequest request) {
        try {
            HandlerExecutionChain handler = handlerMapping.getHandler(request);
            return handler != null && handler.getHandler() instanceof HandlerMethod method
                    && method.hasMethodAnnotation(Idempotent.class);
        } catch (Exception ex) {
            return false;   // no handler: let MVC answer (404/405)
        }
    }

    private static Optional<UUID> currentUserId() {
        Authentication auth = SecurityContextHolder.getContext().getAuthentication();
        return auth != null && auth.getPrincipal() instanceof CurrentUser user ? Optional.of(user.id()) : Optional.empty();
    }

    /** SHA-256 over method, path (with query) and the raw body. */
    private static String requestHash(CachedBodyRequest request) {
        try {
            MessageDigest digest = MessageDigest.getInstance("SHA-256");
            String target = request.getMethod() + " " + request.getRequestURI()
                    + (request.getQueryString() == null ? "" : "?" + request.getQueryString()) + "\n";
            digest.update(target.getBytes(StandardCharsets.UTF_8));
            digest.update(request.body());
            return HexFormat.of().formatHex(digest.digest());
        } catch (NoSuchAlgorithmException ex) {
            throw new IllegalStateException(ex);
        }
    }

    /** Carries a checked failure of the filter chain out of the transaction callback. */
    private static final class ChainFailure extends RuntimeException {

        private final Exception cause;

        ChainFailure(Exception cause) {
            super(cause);
            this.cause = cause;
        }

        ServletException unwrap() {
            return cause instanceof ServletException servlet ? servlet : new ServletException(cause);
        }
    }
}
