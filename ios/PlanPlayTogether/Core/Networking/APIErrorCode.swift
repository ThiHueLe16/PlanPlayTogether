/// An error `code` from the error envelope (contract §11). Clients branch on the code only, never on `message`.
///
/// A struct rather than an enum so a code added on the server later decodes instead of failing the whole response.
struct APIErrorCode: RawRepresentable, Codable, Hashable, Sendable {
    let rawValue: String

    init(rawValue: String) {
        self.rawValue = rawValue
    }

    // 400
    static let validationFailed = APIErrorCode(rawValue: "VALIDATION_FAILED")
    static let otpInvalid = APIErrorCode(rawValue: "OTP_INVALID")

    // 401
    static let unauthenticated = APIErrorCode(rawValue: "UNAUTHENTICATED")
    static let tokenExpired = APIErrorCode(rawValue: "TOKEN_EXPIRED")

    // 403
    static let forbidden = APIErrorCode(rawValue: "FORBIDDEN")
    static let notPlanMember = APIErrorCode(rawValue: "NOT_PLAN_MEMBER")
    static let inviteNotValidForUser = APIErrorCode(rawValue: "INVITE_NOT_VALID_FOR_USER")

    // 404
    static let userNotFound = APIErrorCode(rawValue: "USER_NOT_FOUND")
    static let planNotFound = APIErrorCode(rawValue: "PLAN_NOT_FOUND")
    static let eventNotFound = APIErrorCode(rawValue: "EVENT_NOT_FOUND")
    static let expenseNotFound = APIErrorCode(rawValue: "EXPENSE_NOT_FOUND")
    static let settlementNotFound = APIErrorCode(rawValue: "SETTLEMENT_NOT_FOUND")
    static let inviteNotFound = APIErrorCode(rawValue: "INVITE_NOT_FOUND")
    static let mediaNotFound = APIErrorCode(rawValue: "MEDIA_NOT_FOUND")
    static let messageNotFound = APIErrorCode(rawValue: "MESSAGE_NOT_FOUND")
    static let notFound = APIErrorCode(rawValue: "NOT_FOUND")

    // 409
    static let handleTaken = APIErrorCode(rawValue: "HANDLE_TAKEN")
    static let versionConflict = APIErrorCode(rawValue: "VERSION_CONFLICT")
    static let memberHasOpenBalance = APIErrorCode(rawValue: "MEMBER_HAS_OPEN_BALANCE")
    static let ownerMustTransfer = APIErrorCode(rawValue: "OWNER_MUST_TRANSFER")
    static let guestInUse = APIErrorCode(rawValue: "GUEST_IN_USE")
    static let guestCannotSettle = APIErrorCode(rawValue: "GUEST_CANNOT_SETTLE")
    static let invalidSettlementTransition = APIErrorCode(rawValue: "INVALID_SETTLEMENT_TRANSITION")
    static let settlementAlreadyPending = APIErrorCode(rawValue: "SETTLEMENT_ALREADY_PENDING")
    static let planCurrencyLocked = APIErrorCode(rawValue: "PLAN_CURRENCY_LOCKED")
    static let expenseHasFormerMember = APIErrorCode(rawValue: "EXPENSE_HAS_FORMER_MEMBER")
    static let requestInProgress = APIErrorCode(rawValue: "REQUEST_IN_PROGRESS")

    // 410
    static let otpExpired = APIErrorCode(rawValue: "OTP_EXPIRED")
    static let inviteExpired = APIErrorCode(rawValue: "INVITE_EXPIRED")
    static let inviteRevoked = APIErrorCode(rawValue: "INVITE_REVOKED")
    static let planPurged = APIErrorCode(rawValue: "PLAN_PURGED")

    // 422
    static let idempotencyKeyReused = APIErrorCode(rawValue: "IDEMPOTENCY_KEY_REUSED")
    static let settlementExceedsBalance = APIErrorCode(rawValue: "SETTLEMENT_EXCEEDS_BALANCE")
    static let splitSumMismatch = APIErrorCode(rawValue: "SPLIT_SUM_MISMATCH")
    static let noParticipants = APIErrorCode(rawValue: "NO_PARTICIPANTS")
    static let participantNotMember = APIErrorCode(rawValue: "PARTICIPANT_NOT_MEMBER")
    static let fxRateRequired = APIErrorCode(rawValue: "FX_RATE_REQUIRED")
    static let currencyMismatch = APIErrorCode(rawValue: "CURRENCY_MISMATCH")
    static let amountTooSmall = APIErrorCode(rawValue: "AMOUNT_TOO_SMALL")
    static let mediaNotReady = APIErrorCode(rawValue: "MEDIA_NOT_READY")
    static let eventOutsidePlanDates = APIErrorCode(rawValue: "EVENT_OUTSIDE_PLAN_DATES")
    static let confirmationMismatch = APIErrorCode(rawValue: "CONFIRMATION_MISMATCH")

    // 429
    static let otpTooManyAttempts = APIErrorCode(rawValue: "OTP_TOO_MANY_ATTEMPTS")
    static let rateLimited = APIErrorCode(rawValue: "RATE_LIMITED")

    // 5xx
    static let internalError = APIErrorCode(rawValue: "INTERNAL_ERROR")
    static let smsUnavailable = APIErrorCode(rawValue: "SMS_UNAVAILABLE")
}
