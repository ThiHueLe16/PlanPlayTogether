import Foundation

/// A message I sent that the server hasn't confirmed yet: shown at the end of the chat while sending, or with
/// "Try again" when it failed. It is replaced by the server's message once that arrives (matched by `clientMsgId`).
struct OutgoingMessage: Identifiable, Hashable, Sendable {
    enum Content: Hashable, Sendable {
        case text(String)
        /// A picked photo (our temporary copy) and, once uploaded, its media id.
        case image(file: URL, mediaId: String?)
    }

    enum Status: Hashable, Sendable {
        case sending
        /// Why it wasn't sent; `canRetry` is false when sending it again can't work (offer only removing it).
        case failed(String, canRetry: Bool)
    }

    /// Made once per message; every retry sends the same one, so the server never stores it twice.
    let clientMsgId: String
    var content: Content
    var status: Status

    var id: String { clientMsgId }

    init(clientMsgId: String = UUID().uuidString.lowercased(), content: Content, status: Status = .sending) {
        self.clientMsgId = clientMsgId
        self.content = content
        self.status = status
    }

    var isFailed: Bool {
        if case .failed = status { return true }
        return false
    }

    /// The picked photo's temporary file, for deleting once it's no longer needed.
    var file: URL? {
        guard case .image(let file, _) = content else { return nil }
        return file
    }

    /// What is sent, once there is something to send (an image needs its upload first).
    var body: SendMessageBody? {
        switch content {
        case .text(let text): .text(text, clientMsgId: clientMsgId)
        case .image(_, let mediaId?): .image(mediaId: mediaId, clientMsgId: clientMsgId)
        case .image(_, nil): nil
        }
    }
}
