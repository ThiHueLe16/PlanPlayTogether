import Foundation
@testable import PlanPlayTogether

/// Builds `APIError.server` values for ViewModel tests.
enum ServerErrors {
    static func make(
        _ code: APIErrorCode, status: Int = 400, details: JSONValue? = nil, retryAfter: Int? = nil
    ) -> APIError {
        .server(APIServerError(
            status: status, code: code, message: "Server says no.", details: details, traceId: "t-1",
            retryAfterSeconds: retryAfter))
    }

    /// `400 VALIDATION_FAILED` with one field error.
    static func invalidField(_ field: String) -> APIError {
        make(.validationFailed, details: .object([
            "fieldErrors": .array([.object(["field": .string(field), "message": .string("invalid")])]),
        ]))
    }
}
