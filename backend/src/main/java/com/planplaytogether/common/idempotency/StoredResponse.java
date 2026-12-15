package com.planplaytogether.common.idempotency;

/** A completed idempotent request's answer, replayed for the same key and body: status and JSON body (may be null). */
public record StoredResponse(int status, String body) {
}
