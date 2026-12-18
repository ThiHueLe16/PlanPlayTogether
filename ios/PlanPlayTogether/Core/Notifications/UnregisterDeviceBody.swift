/// `POST /devices/unregister` (contract §12).
struct UnregisterDeviceBody: Encodable, Sendable, CustomStringConvertible {
    let token: String

    var description: String { "UnregisterDeviceBody" }
}
