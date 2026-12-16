package com.planplaytogether.common.error;

import com.planplaytogether.common.web.TraceIdFilter;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import org.jspecify.annotations.Nullable;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.ResponseEntity;
import org.springframework.orm.ObjectOptimisticLockingFailureException;
import org.springframework.security.access.AccessDeniedException;
import org.springframework.web.bind.MethodArgumentNotValidException;
import org.springframework.web.bind.annotation.ExceptionHandler;
import org.springframework.web.bind.annotation.RestControllerAdvice;
import org.springframework.web.context.request.ServletWebRequest;
import org.springframework.web.context.request.WebRequest;
import org.springframework.web.method.annotation.HandlerMethodValidationException;
import org.springframework.web.servlet.mvc.method.annotation.ResponseEntityExceptionHandler;

/**
 * Maps every exception to the error envelope {@code {code, message, details, traceId}} with a code from
 * docs/api-contract.md §11. Spring MVC's own exceptions (malformed JSON, unknown route, wrong method …) go through
 * {@link ResponseEntityExceptionHandler} and end up in {@link #handleExceptionInternal}, so they use the envelope too.
 * Messages never contain secrets: domain messages are written for users, unexpected errors get a generic text.
 */
@RestControllerAdvice
public class ApiExceptionHandler extends ResponseEntityExceptionHandler {

    private static final Logger log = LoggerFactory.getLogger(ApiExceptionHandler.class);

    @ExceptionHandler(DomainException.class)
    ResponseEntity<ErrorResponse> handleDomain(DomainException ex) {
        ResponseEntity.BodyBuilder response = ResponseEntity.status(ex.code().httpStatus());
        Object retryAfter = ex.details().get(DomainException.RETRY_AFTER_SECONDS);
        if (retryAfter != null) {
            response.header(HttpHeaders.RETRY_AFTER, retryAfter.toString());
        }
        return response.body(envelope(ex.code(), ex.getMessage(), ex.details()));
    }

    @ExceptionHandler(ObjectOptimisticLockingFailureException.class)
    ResponseEntity<ErrorResponse> handleOptimisticLock(ObjectOptimisticLockingFailureException ex) {
        return handleDomain(new DomainException(ErrorCode.VERSION_CONFLICT,
                "Someone else changed this in the meantime. Reload and try again."));
    }

    @ExceptionHandler(AccessDeniedException.class)
    ResponseEntity<ErrorResponse> handleAccessDenied(AccessDeniedException ex) {
        return handleDomain(new DomainException(ErrorCode.FORBIDDEN, "You are not allowed to do this."));
    }

    @ExceptionHandler(Exception.class)
    ResponseEntity<ErrorResponse> handleUnexpected(Exception ex) {
        log.error("Unhandled exception", ex);
        return handleDomain(new DomainException(ErrorCode.INTERNAL_ERROR,
                "Something went wrong on our side. Please try again."));
    }

    @Override
    protected @Nullable ResponseEntity<Object> handleMethodArgumentNotValid(MethodArgumentNotValidException ex,
            HttpHeaders headers, HttpStatusCode status, WebRequest request) {
        List<FieldErrorDetail> fieldErrors = new ArrayList<>();
        ex.getBindingResult().getFieldErrors().forEach(error ->
                fieldErrors.add(new FieldErrorDetail(error.getField(), error.getDefaultMessage())));
        ex.getBindingResult().getGlobalErrors().forEach(error ->
                fieldErrors.add(new FieldErrorDetail(error.getObjectName(), error.getDefaultMessage())));
        return validationFailed(fieldErrors);
    }

    @Override
    protected @Nullable ResponseEntity<Object> handleHandlerMethodValidationException(
            HandlerMethodValidationException ex, HttpHeaders headers, HttpStatusCode status, WebRequest request) {
        List<FieldErrorDetail> fieldErrors = new ArrayList<>();
        ex.getParameterValidationResults().forEach(result -> result.getResolvableErrors().forEach(error ->
                fieldErrors.add(new FieldErrorDetail(result.getMethodParameter().getParameterName(),
                        error.getDefaultMessage()))));
        return validationFailed(fieldErrors);
    }

    /** Every other Spring MVC exception (unreadable body, missing parameter, 404 route, 405 …). */
    @Override
    protected @Nullable ResponseEntity<Object> handleExceptionInternal(Exception ex, @Nullable Object body,
            HttpHeaders headers, HttpStatusCode statusCode, WebRequest request) {
        if (request instanceof ServletWebRequest servletRequest && servletRequest.getResponse() != null
                && servletRequest.getResponse().isCommitted()) {
            return null;   // too late to write an error body (same guard as the base class)
        }
        ErrorCode code;
        String message;
        if (statusCode.value() == HttpStatus.NOT_FOUND.value()) {
            code = ErrorCode.NOT_FOUND;
            message = "No such endpoint.";
        } else if (statusCode.is4xxClientError()) {
            code = ErrorCode.VALIDATION_FAILED;
            message = "The request is malformed.";
        } else {
            log.error("Spring MVC error", ex);
            code = ErrorCode.INTERNAL_ERROR;
            message = "Something went wrong on our side. Please try again.";
        }
        return ResponseEntity.status(statusCode).headers(headers).body(envelope(code, message, Map.of()));
    }

    private ResponseEntity<Object> validationFailed(List<FieldErrorDetail> fieldErrors) {
        return ResponseEntity.badRequest().body(envelope(ErrorCode.VALIDATION_FAILED,
                "Some fields are invalid.", Map.of("fieldErrors", fieldErrors)));
    }

    private static ErrorResponse envelope(ErrorCode code, String message, Map<String, Object> details) {
        return new ErrorResponse(code.name(), message, details, TraceIdFilter.current());
    }
}
