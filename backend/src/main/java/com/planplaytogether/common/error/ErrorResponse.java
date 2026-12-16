package com.planplaytogether.common.error;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.Map;

/** The error envelope every non-2xx response uses (docs/api-contract.md §1). Empty {@code details} are omitted. */
@JsonInclude(JsonInclude.Include.NON_EMPTY)
public record ErrorResponse(String code, String message, Map<String, Object> details, String traceId) {
}
