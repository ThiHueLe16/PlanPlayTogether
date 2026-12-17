import Foundation

/// STOMP 1.2 heart-beat negotiation: each side sends at the larger of what it offers and the other side wants;
/// zero on either side switches that direction off.
struct StompHeartbeat: Hashable, Sendable {
    /// How often the client sends a heart-beat; `nil` = never.
    let outgoing: Duration?
    /// How often the server promised to send something; `nil` = no liveness check.
    let incoming: Duration?

    /// - Parameters:
    ///   - offered: the client's `heart-beat` value for both directions, in milliseconds.
    ///   - serverHeader: the CONNECTED frame's `heart-beat` header (`"sx,sy"`).
    init(offered: Int, serverHeader: String?) {
        let server = (serverHeader ?? "0,0").split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        let serverSends = server.count == 2 ? server[0] : 0
        let serverWants = server.count == 2 ? server[1] : 0
        outgoing = offered > 0 && serverWants > 0 ? .milliseconds(max(offered, serverWants)) : nil
        incoming = offered > 0 && serverSends > 0 ? .milliseconds(max(offered, serverSends)) : nil
    }
}