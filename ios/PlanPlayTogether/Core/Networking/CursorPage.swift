/// One page of a cursor-paginated list: `{"items": [...], "nextCursor": "..."}`; `nextCursor` is omitted on the last page.
struct CursorPage<Item: Decodable & Sendable>: Decodable, Sendable {
    let items: [Item]
    let nextCursor: String?

    var hasMore: Bool { nextCursor != nil }

    /// The request for the page after this one, or `nil` on the last page.
    func nextPage(limit: Int = PageRequest.defaultLimit) -> PageRequest? {
        nextCursor.map { PageRequest(cursor: $0, limit: limit) }
    }
}

extension CursorPage: Equatable where Item: Equatable {}
