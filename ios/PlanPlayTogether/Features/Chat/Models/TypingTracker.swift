import Foundation

/// Who is typing right now: each TYPING signal counts for `window` (the server passes at most one per 3 s and
/// person), and a message from that person ends it at once.
struct TypingTracker: Sendable {
    static let window: TimeInterval = 5

    private var lastSignal: [String: (name: String, at: Date)] = [:]

    init() {}

    mutating func noteTyping(_ person: UserSummary, at date: Date) {
        lastSignal[person.id] = (person.name, date)
    }

    mutating func stopped(_ personId: String) {
        lastSignal[personId] = nil
    }

    /// The names of those typing at `date`, sorted; forgets the ones whose signal ran out.
    mutating func names(at date: Date) -> [String] {
        lastSignal = lastSignal.filter { date.timeIntervalSince($0.value.at) < Self.window }
        return lastSignal.values.map(\.name).sorted()
    }
}
