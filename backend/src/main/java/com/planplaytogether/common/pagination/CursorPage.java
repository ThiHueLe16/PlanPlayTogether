package com.planplaytogether.common.pagination;

import com.fasterxml.jackson.annotation.JsonInclude;
import java.util.List;

/**
 * The contract's page shape: {@code {"items": [...], "nextCursor": "..."}}; {@code nextCursor} is omitted on the
 * last page. Cursors are opaque to clients; each list endpoint defines its own keyset encoding.
 */
@JsonInclude(JsonInclude.Include.NON_NULL)
public record CursorPage<T>(List<T> items, String nextCursor) {
}
