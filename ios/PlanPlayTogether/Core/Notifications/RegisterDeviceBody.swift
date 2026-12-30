/// `PUT /devices` (contract §12). The token travels only in the body, never in a URL.
struct RegisterDeviceBody: Encodable, Sendable, CustomStringConvertible {
    let token: String
    let environment: PushEnvironment

    var description: String { "RegisterDeviceBody(environment: \(environment.rawValue))" }
}
