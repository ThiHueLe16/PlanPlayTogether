package com.planplaytogether.chat.api;

import com.planplaytogether.common.error.DomainException;
import com.planplaytogether.common.error.ErrorCode;
import com.planplaytogether.common.error.ErrorResponse;
import com.planplaytogether.common.error.FieldErrorDetail;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.springframework.messaging.converter.MessageConversionException;
import org.springframework.messaging.handler.annotation.support.MethodArgumentNotValidException;

/** Exceptions from STOMP handling → the contract's error envelope (§1); unknown failures → INTERNAL_ERROR. */
final class StompErrors {

    private StompErrors() {
    }

    static ErrorResponse envelope(Throwable ex) {
        String traceId = UUID.randomUUID().toString();
        DomainException domain = find(ex, DomainException.class);
        if (domain != null) {
            return new ErrorResponse(domain.code().name(), domain.getMessage(), domain.details(), traceId);
        }
        MethodArgumentNotValidException invalid = find(ex, MethodArgumentNotValidException.class);
        if (invalid != null && invalid.getBindingResult() != null) {
            List<FieldErrorDetail> fields = invalid.getBindingResult().getFieldErrors().stream()
                    .map(error -> new FieldErrorDetail(error.getField(), error.getDefaultMessage()))
                    .toList();
            return new ErrorResponse(ErrorCode.VALIDATION_FAILED.name(), "Some fields are invalid.",
                    Map.of("fieldErrors", fields), traceId);
        }
        if (find(ex, MessageConversionException.class) != null) {
            return new ErrorResponse(ErrorCode.VALIDATION_FAILED.name(), "The message body could not be read.",
                    Map.of("fieldErrors", List.of(new FieldErrorDetail("body", "is not valid JSON"))), traceId);
        }
        return new ErrorResponse(ErrorCode.INTERNAL_ERROR.name(), "Something went wrong.", Map.of(), traceId);
    }

    private static <T extends Throwable> T find(Throwable ex, Class<T> type) {
        for (Throwable cause = ex; cause != null; cause = cause.getCause()) {
            if (type.isInstance(cause)) {
                return type.cast(cause);
            }
        }
        return null;
    }
}
