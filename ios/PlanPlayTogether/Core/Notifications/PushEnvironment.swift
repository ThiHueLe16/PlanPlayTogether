/// Which APNs servers the device token belongs to (contract §12 `environment`).
enum PushEnvironment: String, Codable, Sendable {
    case sandbox = "SANDBOX"
    case production = "PRODUCTION"

    /// Debug builds are signed for development, so their tokens are sandbox tokens.
    static var current: PushEnvironment {
        #if DEBUG
        .sandbox
        #else
        .production
        #endif
    }
}
