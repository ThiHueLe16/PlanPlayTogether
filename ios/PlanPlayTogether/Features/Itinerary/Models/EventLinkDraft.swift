import Foundation

/// One link row of the event form, as typed.
struct EventLinkDraft: Hashable, Sendable, Identifiable {
    let id: UUID
    var label: String
    var url: String

    init(id: UUID = UUID(), label: String = "", url: String = "") {
        self.id = id
        self.label = label
        self.url = url
    }

    init(_ link: EventLink) {
        self.init(label: link.label ?? "", url: link.url.absoluteString)
    }

    /// Nothing typed: the row is left out.
    var isBlank: Bool {
        label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
