package com.planplaytogether.common.error;

import java.util.Collections;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.Objects;

/**
 * A business-rule violation with a contract error code. The API layer (Phase 3) maps it to the error envelope
 * {@code {code, message, details, traceId}}. {@code message} is user-facing English and must never contain
 * secrets (OTPs, tokens, proof URLs).
 */
public class DomainException extends RuntimeException {

    /** A detail (seconds) that the API layer also sends as the {@code Retry-After} header. */
    public static final String RETRY_AFTER_SECONDS = "retryAfterSeconds";

    private final ErrorCode code;
    private final Map<String, Object> details;

    public DomainException(ErrorCode code, String message) {
        this(code, message, Map.of());
    }

    public DomainException(ErrorCode code, String message, Map<String, Object> details) {
        super(message);
        this.code = Objects.requireNonNull(code, "code");
        Map<String, Object> nonNull = new LinkedHashMap<>();
        Objects.requireNonNull(details, "details").forEach((key, value) -> {
            if (value != null) {
                nonNull.put(key, value);   // responses omit absent fields rather than sending null
            }
        });
        this.details = Collections.unmodifiableMap(nonNull);
    }

    /** {@code 400 VALIDATION_FAILED} for one field, shaped like Bean Validation errors ({@code details.fieldErrors}). */
    public static DomainException invalidField(String field, String message) {
        return new DomainException(ErrorCode.VALIDATION_FAILED, "Some fields are invalid.",
                Map.of("fieldErrors", List.of(new FieldErrorDetail(field, message))));
    }

    public ErrorCode code() {
        return code;
    }

    public Map<String, Object> details() {
        return details;
    }
}
