package com.planplaytogether.common.error;

/** One entry of {@code details.fieldErrors} in a {@code VALIDATION_FAILED} response. */
public record FieldErrorDetail(String field, String message) {
}
