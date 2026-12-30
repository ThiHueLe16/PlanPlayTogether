import Foundation

/// The profile calls profile setup needs (contract §4).
enum ProfileEndpoints {
    static let me = Endpoint<UserProfile>(.get, "/users/me")

    static func handleAvailability(_ handle: String) -> Endpoint<HandleAvailability> {
        Endpoint(.get, "/users/handle-availability", query: [URLQueryItem(name: "handle", value: handle)])
    }

    static func update(_ body: ProfileUpdateBody) -> Endpoint<UserProfile> {
        Endpoint(.patch, "/users/me", body: body)
    }
}
