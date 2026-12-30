import Foundation

/// The APNs device token as the server takes it: lower-case hex.
enum DeviceToken {
    static func hex(_ token: Data) -> String {
        token.map { String(format: "%02x", $0) }.joined()
    }
}
