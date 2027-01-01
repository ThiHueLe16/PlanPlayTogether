package com.planplaytogether.common.error;

/**
 * Every error code from docs/api-contract.md §11 with its HTTP status. Clients branch on the code only,
 * so names here must match the contract exactly. Kept free of Spring types so pure domain code can use it.
 */
public enum ErrorCode {

    VALIDATION_FAILED(400),
    OTP_INVALID(400),

    UNAUTHENTICATED(401),
    TOKEN_EXPIRED(401),

    FORBIDDEN(403),
    NOT_PLAN_MEMBER(403),
    INVITE_NOT_VALID_FOR_USER(403),

    USER_NOT_FOUND(404),
    PLAN_NOT_FOUND(404),
    EVENT_NOT_FOUND(404),
    EXPENSE_NOT_FOUND(404),
    SETTLEMENT_NOT_FOUND(404),
    INVITE_NOT_FOUND(404),
    MEDIA_NOT_FOUND(404),
    MESSAGE_NOT_FOUND(404),
    NOT_FOUND(404),

    HANDLE_TAKEN(409),
    VERSION_CONFLICT(409),
    MEMBER_HAS_OPEN_BALANCE(409),
    OWNER_MUST_TRANSFER(409),
    INVALID_SETTLEMENT_TRANSITION(409),
    SETTLEMENT_ALREADY_PENDING(409),
    PLAN_CURRENCY_LOCKED(409),
    EXPENSE_HAS_FORMER_MEMBER(409),
    REQUEST_IN_PROGRESS(409),
    GUEST_IN_USE(409),

    OTP_EXPIRED(410),
    INVITE_EXPIRED(410),
    INVITE_REVOKED(410),
    PLAN_PURGED(410),

    IDEMPOTENCY_KEY_REUSED(422),
    CONFIRMATION_MISMATCH(422),
    SPLIT_SUM_MISMATCH(422),
    NO_PARTICIPANTS(422),
    PARTICIPANT_NOT_MEMBER(422),
    FX_RATE_REQUIRED(422),
    CURRENCY_MISMATCH(422),
    AMOUNT_TOO_SMALL(422),
    SETTLEMENT_EXCEEDS_BALANCE(422),
    MEDIA_NOT_READY(422),
    EVENT_OUTSIDE_PLAN_DATES(422),
    GUEST_CANNOT_SETTLE(422),

    OTP_TOO_MANY_ATTEMPTS(429),
    RATE_LIMITED(429),

    INTERNAL_ERROR(500),

    SMS_UNAVAILABLE(503);

    private final int httpStatus;

    ErrorCode(int httpStatus) {
        this.httpStatus = httpStatus;
    }

    public int httpStatus() {
        return httpStatus;
    }
}
