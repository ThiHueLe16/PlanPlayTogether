import Foundation

/// `?cursor=<opaque>&limit=<n>` of a cursor-paginated list (contract §1).
struct PageRequest: Hashable, Sendable {
    static let defaultLimit = 30
    static let maxLimit = 100

    let cursor: String?
    let limit: Int

    init(cursor: String? = nil, limit: Int = PageRequest.defaultLimit) {
        self.cursor = cursor
        self.limit = min(max(limit, 1), PageRequest.maxLimit)
    }

    var queryItems: [URLQueryItem] {
        var items = [URLQueryItem(name: "limit", value: String(limit))]
        if let cursor {
            items.insert(URLQueryItem(name: "cursor", value: cursor), at: 0)
        }
        return items
    }
}
